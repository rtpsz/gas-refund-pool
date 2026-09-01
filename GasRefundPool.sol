// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title GasRefundPool
/// @notice Records gas spend per account and pays refunds from a funded pool.
/// @dev Standalone contract for solc 0.8.20+. No imports or external dependencies.
contract GasRefundPool {
    struct Account {
        uint256 gasSpent;
        uint256 gasRefunded;
        uint256 refundedWei;
        uint256 lastRecordedAt;
        bool exists;
    }

    struct RefundReceipt {
        address user;
        uint256 gasAmount;
        uint256 refundAmount;
        uint256 timestamp;
    }

    address public immutable admin;
    uint256 public poolBalance;
    uint256 public totalGasSpent;
    uint256 public totalRefunded;
    uint256 public refundRateWeiPerGas;
    uint256 public maxGasPerRecord;
    uint256 public maxRefundPerCall;
    bool public paused;

    mapping(address => Account) private _accounts;
    address[] private _users;
    RefundReceipt[] private _receipts;

    event PoolFunded(address indexed funder, uint256 amount, uint256 newBalance);
    event PoolWithdrawn(address indexed to, uint256 amount, uint256 newBalance);
    event GasRecorded(address indexed user, uint256 gasAmount, uint256 cumulativeGasSpent, uint256 timestamp);
    event RefundPaid(address indexed user, uint256 indexed receiptId, uint256 gasAmount, uint256 refundAmount, uint256 timestamp);
    event RefundRateUpdated(uint256 oldRate, uint256 newRate);
    event LimitsUpdated(uint256 maxGasPerRecord, uint256 maxRefundPerCall);
    event PauseChanged(bool paused);

    error NotAdmin();
    error ContractPaused();
    error ZeroAddress();
    error ZeroAmount();
    error GasAmountExceedsLimit();
    error InsufficientPool();
    error NoGasToRefund();
    error RefundCapTooSmall();
    error TransferFailed();
    error RateNotSet();
    error ReceiptNotFound();
    error IndexOutOfBounds();

    modifier onlyAdmin() {
        if (msg.sender != admin) revert NotAdmin();
        _;
    }

    modifier whenNotPaused() {
        if (paused) revert ContractPaused();
        _;
    }

    constructor(uint256 initialRate, uint256 initialMaxGasPerRecord, uint256 initialMaxRefundPerCall) {
        if (initialMaxGasPerRecord == 0 || initialMaxRefundPerCall == 0) revert ZeroAmount();
        admin = msg.sender;
        refundRateWeiPerGas = initialRate;
        maxGasPerRecord = initialMaxGasPerRecord;
        maxRefundPerCall = initialMaxRefundPerCall;
    }

    receive() external payable {
        fundPool();
    }

    function fundPool() public payable {
        if (msg.value == 0) revert ZeroAmount();
        poolBalance += msg.value;
        emit PoolFunded(msg.sender, msg.value, poolBalance);
    }

    function setRefundRate(uint256 newRate) external onlyAdmin {
        uint256 oldRate = refundRateWeiPerGas;
        refundRateWeiPerGas = newRate;
        emit RefundRateUpdated(oldRate, newRate);
    }

    function setLimits(uint256 newMaxGasPerRecord, uint256 newMaxRefundPerCall) external onlyAdmin {
        if (newMaxGasPerRecord == 0 || newMaxRefundPerCall == 0) revert ZeroAmount();
        maxGasPerRecord = newMaxGasPerRecord;
        maxRefundPerCall = newMaxRefundPerCall;
        emit LimitsUpdated(newMaxGasPerRecord, newMaxRefundPerCall);
    }

    function setPaused(bool newPaused) external onlyAdmin {
        paused = newPaused;
        emit PauseChanged(newPaused);
    }

    function recordGas(uint256 gasAmount) external whenNotPaused {
        _recordGas(msg.sender, gasAmount);
    }

    function recordGasFor(address user, uint256 gasAmount) external onlyAdmin whenNotPaused {
        _recordGas(user, gasAmount);
    }

    function recordGasBatch(address[] calldata users, uint256[] calldata gasAmounts) external onlyAdmin whenNotPaused {
        if (users.length != gasAmounts.length) revert IndexOutOfBounds();
        for (uint256 i = 0; i < users.length; i++) {
            _recordGas(users[i], gasAmounts[i]);
        }
    }

    function refund() external whenNotPaused returns (uint256 receiptId) {
        return _refundFor(msg.sender);
    }

    function refundFor(address user) external onlyAdmin whenNotPaused returns (uint256 receiptId) {
        return _refundFor(user);
    }

    function withdrawUnused(address payable to, uint256 amount) external onlyAdmin {
        if (to == address(0)) revert ZeroAddress();
        if (amount == 0) revert ZeroAmount();
        if (amount > poolBalance) revert InsufficientPool();
        poolBalance -= amount;
        emit PoolWithdrawn(to, amount, poolBalance);
        (bool ok, ) = to.call{value: amount}("");
        if (!ok) revert TransferFailed();
    }

    function accountOf(address user) external view returns (uint256 gasSpent, uint256 gasRefunded, uint256 refundedWei, uint256 lastRecordedAt, bool exists) {
        Account storage account = _accounts[user];
        return (account.gasSpent, account.gasRefunded, account.refundedWei, account.lastRecordedAt, account.exists);
    }

    function refundableGasOf(address user) public view returns (uint256) {
        Account storage account = _accounts[user];
        return account.gasSpent - account.gasRefunded;
    }

    function quoteRefund(address user) external view returns (uint256 gasAmount, uint256 refundAmount) {
        uint256 refundable = refundableGasOf(user);
        if (refundable == 0 || refundRateWeiPerGas == 0) {
            return (0, 0);
        }
        gasAmount = refundable;
        refundAmount = gasAmount * refundRateWeiPerGas;
        if (refundAmount > maxRefundPerCall) {
            gasAmount = maxRefundPerCall / refundRateWeiPerGas;
            refundAmount = gasAmount * refundRateWeiPerGas;
        }
    }

    function receiptCount() external view returns (uint256) {
        return _receipts.length;
    }

    function receiptAt(uint256 receiptId) external view returns (RefundReceipt memory) {
        if (receiptId >= _receipts.length) revert ReceiptNotFound();
        return _receipts[receiptId];
    }

    function usersLength() external view returns (uint256) {
        return _users.length;
    }

    function userAt(uint256 index) external view returns (address) {
        if (index >= _users.length) revert IndexOutOfBounds();
        return _users[index];
    }

    function _recordGas(address user, uint256 gasAmount) internal {
        if (user == address(0)) revert ZeroAddress();
        if (gasAmount == 0) revert ZeroAmount();
        if (gasAmount > maxGasPerRecord) revert GasAmountExceedsLimit();

        Account storage account = _accounts[user];
        if (!account.exists) {
            account.exists = true;
            _users.push(user);
        }
        account.gasSpent += gasAmount;
        account.lastRecordedAt = block.timestamp;
        totalGasSpent += gasAmount;
        emit GasRecorded(user, gasAmount, account.gasSpent, block.timestamp);
    }

    function _refundFor(address user) internal returns (uint256 receiptId) {
        if (refundRateWeiPerGas == 0) revert RateNotSet();
        Account storage account = _accounts[user];
        uint256 refundable = account.gasSpent - account.gasRefunded;
        if (refundable == 0) revert NoGasToRefund();

        uint256 gasAmount = refundable;
        uint256 refundAmount = gasAmount * refundRateWeiPerGas;
        if (refundAmount > maxRefundPerCall) {
            gasAmount = maxRefundPerCall / refundRateWeiPerGas;
            if (gasAmount == 0) revert RefundCapTooSmall();
            refundAmount = gasAmount * refundRateWeiPerGas;
        }
        if (refundAmount > poolBalance) revert InsufficientPool();

        account.gasRefunded += gasAmount;
        account.refundedWei += refundAmount;
        poolBalance -= refundAmount;
        totalRefunded += refundAmount;

        receiptId = _receipts.length;
        _receipts.push(RefundReceipt({user: user, gasAmount: gasAmount, refundAmount: refundAmount, timestamp: block.timestamp}));
        emit RefundPaid(user, receiptId, gasAmount, refundAmount, block.timestamp);

        (bool ok, ) = payable(user).call{value: refundAmount}("");
        if (!ok) revert TransferFailed();
    }
}
