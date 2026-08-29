// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title GasRefundPool
/// @notice Minimal pool scaffold for gas refund accounting.
contract GasRefundPool {
    address public immutable admin;
    uint256 public poolBalance;

    event PoolFunded(address indexed funder, uint256 amount, uint256 newBalance);

    error ZeroAmount();

    constructor() {
        admin = msg.sender;
    }

    receive() external payable {
        fundPool();
    }

    function fundPool() public payable {
        if (msg.value == 0) revert ZeroAmount();
        poolBalance += msg.value;
        emit PoolFunded(msg.sender, msg.value, poolBalance);
    }
}
