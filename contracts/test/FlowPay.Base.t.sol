// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {FlowPay} from "../FlowPay.sol";
import {MockERC20} from "../test-helpers/MockERC20.sol";

abstract contract FlowPayTestBase is Test {
    FlowPay internal pay;
    MockERC20 internal usdc;

    address internal owner = makeAddr("owner");
    address internal alice = makeAddr("alice"); // payer
    address internal bob = makeAddr("bob"); // recipient
    address internal carol = makeAddr("carol"); // random third party / executor

    uint256 internal constant ONCE = 0;
    uint256 internal constant WEEKLY = 1;
    uint256 internal constant MONTHLY = 2;
    uint256 internal constant WEEK = 7 days;
    uint256 internal constant MONTH = 30 days;
    uint256 internal constant FUND = 10_000e6;

    function setUp() public virtual {
        vm.warp(1_700_000_000);
        usdc = new MockERC20("Mock USDC", "USDC", 6);
        pay = new FlowPay(address(usdc), owner);
        usdc.mint(alice, FUND);
        vm.prank(alice);
        usdc.approve(address(pay), type(uint256).max);
    }

    function _create(uint8 freq, uint256 amount, uint256 start) internal returns (uint256 id) {
        vm.prank(alice);
        id = pay.createSchedule(bob, amount, freq, start, "Rent", "Housing");
    }

    function _next(uint256 id) internal view returns (uint256 n) {
        (,,,,, n,,,) = pay.getSchedule(id);
    }

    function _active(uint256 id) internal view returns (bool a) {
        (,,,,,,,, a) = pay.getSchedule(id);
    }
}
