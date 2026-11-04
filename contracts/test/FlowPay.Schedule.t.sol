// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {FlowPayTestBase} from "./FlowPay.Base.t.sol";
import {FlowPay} from "../FlowPay.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";

contract FlowPayScheduleTest is FlowPayTestBase {
    // ---------------- constructor ----------------

    function test_Deploy_SetsState() public view {
        assertEq(address(pay.USDC()), address(usdc));
        assertEq(pay.owner(), owner);
        assertEq(pay.nextScheduleId(), 1);
        assertFalse(pay.paused());
    }

    function test_Deploy_RevertsOnZeroUsdc() public {
        vm.expectRevert(abi.encodeWithSelector(FlowPay.InvalidUSDC.selector, address(0)));
        new FlowPay(address(0), owner);
    }

    function test_Deploy_RevertsOnEoaUsdc() public {
        vm.expectRevert(abi.encodeWithSelector(FlowPay.InvalidUSDC.selector, carol));
        new FlowPay(carol, owner);
    }

    function test_Deploy_RevertsOnZeroOwner() public {
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableInvalidOwner.selector, address(0)));
        new FlowPay(address(usdc), address(0));
    }

    // ---------------- createSchedule ----------------

    function test_Create_StoresScheduleAndMovesNoFunds() public {
        uint256 start = block.timestamp + 1 days;
        vm.prank(alice);
        uint256 id = pay.createSchedule(bob, 50e6, 1, start, "Rent", "Housing");
        assertEq(id, 1);
        assertEq(pay.nextScheduleId(), 2);
        assertEq(pay.scheduleCount(alice), 1);
        (
            address o,
            address r,
            uint256 amt,
            uint8 f,
            uint256 sd,
            uint256 ne,
            string memory label,
            string memory cat,
            bool active
        ) = pay.getSchedule(id);
        assertEq(o, alice);
        assertEq(r, bob);
        assertEq(amt, 50e6);
        assertEq(f, 1);
        assertEq(sd, start);
        assertEq(ne, start);
        assertEq(label, "Rent");
        assertEq(cat, "Housing");
        assertTrue(active);
        assertEq(usdc.balanceOf(alice), FUND);
        assertEq(usdc.balanceOf(address(pay)), 0);
    }

    function test_Create_EmitsScheduleCreated() public {
        vm.expectEmit(true, true, false, true, address(pay));
        emit FlowPay.ScheduleCreated(1, alice, bob, 50e6);
        _create(1, 50e6, 0);
    }

    function test_Create_PastOrZeroStartRaisedToNow() public {
        uint256 a = _create(0, 1e6, 0);
        uint256 b = _create(0, 1e6, block.timestamp - 100);
        assertEq(_next(a), block.timestamp);
        assertEq(_next(b), block.timestamp);
        (,,,, uint256 sd,,,,) = pay.getSchedule(b);
        assertEq(sd, block.timestamp);
    }

    function test_Create_IdsIncrementAndCountPerOwner() public {
        _create(0, 1e6, 0);
        _create(0, 1e6, 0);
        vm.prank(carol);
        uint256 id = pay.createSchedule(bob, 1e6, 0, 0, "", "");
        assertEq(id, 3);
        assertEq(pay.scheduleCount(alice), 2);
        assertEq(pay.scheduleCount(carol), 1);
    }

    function test_Create_AcceptsMaxLengthsAndMaxAmount() public {
        string memory l = new string(64);
        string memory c = new string(32);
        vm.prank(alice);
        pay.createSchedule(bob, type(uint96).max, 2, 0, l, c);
    }

    function test_Create_RevertsZeroRecipient() public {
        vm.expectRevert(abi.encodeWithSelector(FlowPay.InvalidRecipient.selector, address(0)));
        vm.prank(alice);
        pay.createSchedule(address(0), 1, 0, 0, "", "");
    }

    function test_Create_RevertsSelfRecipient() public {
        vm.expectRevert(abi.encodeWithSelector(FlowPay.InvalidRecipient.selector, address(pay)));
        vm.prank(alice);
        pay.createSchedule(address(pay), 1, 0, 0, "", "");
    }

    function test_Create_RevertsZeroAmount() public {
        vm.expectRevert(abi.encodeWithSelector(FlowPay.InvalidAmount.selector, 0));
        vm.prank(alice);
        pay.createSchedule(bob, 0, 0, 0, "", "");
    }

    function test_Create_RevertsAmountAboveUint96() public {
        uint256 big = uint256(type(uint96).max) + 1;
        vm.expectRevert(abi.encodeWithSelector(FlowPay.InvalidAmount.selector, big));
        vm.prank(alice);
        pay.createSchedule(bob, big, 0, 0, "", "");
    }

    function test_Create_RevertsBadFrequency() public {
        vm.expectRevert(abi.encodeWithSelector(FlowPay.InvalidFrequency.selector, uint8(3)));
        vm.prank(alice);
        pay.createSchedule(bob, 1, 3, 0, "", "");
    }

    function test_Create_RevertsLabelTooLong() public {
        string memory l = new string(65);
        vm.expectRevert(abi.encodeWithSelector(FlowPay.LabelTooLong.selector, 65, 64));
        vm.prank(alice);
        pay.createSchedule(bob, 1, 0, 0, l, "");
    }

    function test_Create_RevertsCategoryTooLong() public {
        string memory c = new string(33);
        vm.expectRevert(abi.encodeWithSelector(FlowPay.CategoryTooLong.selector, 33, 32));
        vm.prank(alice);
        pay.createSchedule(bob, 1, 0, 0, "", c);
    }

    function test_Create_RevertsStartAboveUint64() public {
        uint256 t = uint256(type(uint64).max) + 1;
        vm.expectRevert(abi.encodeWithSelector(FlowPay.TimestampOutOfRange.selector, t));
        vm.prank(alice);
        pay.createSchedule(bob, 1, 0, t, "", "");
    }

    function test_Create_RevertsWhenPaused() public {
        vm.prank(owner);
        pay.pause();
        vm.expectRevert(Pausable.EnforcedPause.selector);
        vm.prank(alice);
        pay.createSchedule(bob, 1, 0, 0, "", "");
    }

    function test_Create_WorksWithoutAllowanceOrBalance() public {
        vm.prank(carol); // no funds, no approval
        uint256 id = pay.createSchedule(bob, 999e6, 0, 0, "", "");
        assertTrue(_active(id));
    }

    // ---------------- executeSchedule ----------------

    function test_Execute_OnceDeactivatesAndPays() public {
        uint256 id = _create(0, 50e6, 0);
        vm.prank(carol);
        pay.executeSchedule(id);
        assertEq(usdc.balanceOf(bob), 50e6);
        assertEq(usdc.balanceOf(alice), FUND - 50e6);
        assertEq(usdc.balanceOf(carol), 0);
        assertEq(usdc.balanceOf(address(pay)), 0);
        assertFalse(_active(id));
    }

    function test_Execute_OnceCannotRunTwice() public {
        uint256 id = _create(0, 50e6, 0);
        pay.executeSchedule(id);
        vm.expectRevert(abi.encodeWithSelector(FlowPay.InactiveSchedule.selector, id));
        pay.executeSchedule(id);
        assertEq(usdc.balanceOf(bob), 50e6);
    }

    function test_Execute_EmitsScheduleExecuted() public {
        uint256 id = _create(0, 50e6, 0);
        vm.expectEmit(true, false, false, true, address(pay));
        emit FlowPay.ScheduleExecuted(id, 50e6);
        pay.executeSchedule(id);
    }

    function test_Execute_WeeklyAdvancesOnePeriod() public {
        uint256 start = block.timestamp;
        uint256 id = _create(1, 10e6, 0);
        pay.executeSchedule(id);
        assertEq(_next(id), start + WEEK);
        assertTrue(_active(id));
        vm.expectRevert(abi.encodeWithSelector(FlowPay.ScheduleNotDue.selector, id, start + WEEK));
        pay.executeSchedule(id);
        skip(WEEK);
        pay.executeSchedule(id);
        assertEq(_next(id), start + 2 * WEEK);
        assertEq(usdc.balanceOf(bob), 20e6);
    }

    function test_Execute_MonthlyAdvances30Days() public {
        uint256 start = block.timestamp;
        uint256 id = _create(2, 10e6, 0);
        pay.executeSchedule(id);
        assertEq(_next(id), start + MONTH);
    }

    function test_Execute_LateScheduleCatchesUpOnePeriodPerCall() public {
        uint256 start = block.timestamp;
        uint256 id = _create(1, 10e6, 0);
        skip(3 * WEEK + 1); // 4 periods due: start, +1w, +2w, +3w
        for (uint256 i = 1; i <= 4; i++) {
            pay.executeSchedule(id);
            assertEq(_next(id), start + i * WEEK);
            assertEq(usdc.balanceOf(bob), i * 10e6);
        }
        vm.expectRevert(abi.encodeWithSelector(FlowPay.ScheduleNotDue.selector, id, start + 4 * WEEK));
        pay.executeSchedule(id);
    }

    function test_Execute_RevertsNotDue() public {
        uint256 start = block.timestamp + 1 days;
        uint256 id = _create(0, 1e6, start);
        vm.expectRevert(abi.encodeWithSelector(FlowPay.ScheduleNotDue.selector, id, start));
        pay.executeSchedule(id);
        vm.warp(start - 1);
        vm.expectRevert(abi.encodeWithSelector(FlowPay.ScheduleNotDue.selector, id, start));
        pay.executeSchedule(id);
        vm.warp(start); // exactly due
        pay.executeSchedule(id);
        assertEq(usdc.balanceOf(bob), 1e6);
    }

    function test_Execute_RevertsUnknown() public {
        vm.expectRevert(abi.encodeWithSelector(FlowPay.UnknownSchedule.selector, 42));
        pay.executeSchedule(42);
        vm.expectRevert(abi.encodeWithSelector(FlowPay.UnknownSchedule.selector, 0));
        pay.executeSchedule(0);
    }

    function test_Execute_RevertsCancelled() public {
        uint256 id = _create(1, 1e6, 0);
        vm.prank(alice);
        pay.cancelSchedule(id);
        vm.expectRevert(abi.encodeWithSelector(FlowPay.InactiveSchedule.selector, id));
        pay.executeSchedule(id);
    }

    function test_Execute_RevertsWhenPaused() public {
        uint256 id = _create(1, 1e6, 0);
        vm.prank(owner);
        pay.pause();
        vm.expectRevert(Pausable.EnforcedPause.selector);
        pay.executeSchedule(id);
    }

    function test_Execute_ResumesAfterUnpause() public {
        uint256 id = _create(1, 1e6, 0);
        vm.prank(owner);
        pay.pause();
        vm.prank(owner);
        pay.unpause();
        pay.executeSchedule(id);
        assertEq(usdc.balanceOf(bob), 1e6);
    }

    function test_Execute_InsufficientBalanceRevertsAndLeavesStateUnchanged() public {
        uint256 id = _create(1, FUND + 1, 0);
        uint256 nextBefore = _next(id);
        vm.expectRevert();
        pay.executeSchedule(id);
        assertEq(_next(id), nextBefore);
        assertTrue(_active(id));
        assertEq(usdc.balanceOf(bob), 0);
        // top up and retry succeeds
        usdc.mint(alice, 1);
        pay.executeSchedule(id);
        assertEq(usdc.balanceOf(bob), FUND + 1);
    }

    function test_Execute_InsufficientAllowanceRevertsAndOnceStaysActive() public {
        vm.prank(alice);
        usdc.approve(address(pay), 0);
        uint256 id = _create(0, 5e6, 0);
        vm.expectRevert();
        pay.executeSchedule(id);
        assertTrue(_active(id)); // S6: deactivation rolled back
        vm.prank(alice);
        usdc.approve(address(pay), 5e6);
        pay.executeSchedule(id);
        assertFalse(_active(id));
    }

    // ---------------- cancelSchedule ----------------

    function test_Cancel_OwnerDeactivatesAndEmits() public {
        uint256 id = _create(1, 1e6, 0);
        vm.expectEmit(true, false, false, true, address(pay));
        emit FlowPay.ScheduleCancelled(id);
        vm.prank(alice);
        pay.cancelSchedule(id);
        assertFalse(_active(id));
    }

    function test_Cancel_WorksWhilePaused() public {
        uint256 id = _create(1, 1e6, 0);
        vm.prank(owner);
        pay.pause();
        vm.prank(alice);
        pay.cancelSchedule(id);
        assertFalse(_active(id));
    }

    function test_Cancel_RevertsForNonOwner() public {
        uint256 id = _create(1, 1e6, 0);
        vm.expectRevert(abi.encodeWithSelector(FlowPay.NotScheduleOwner.selector, id));
        vm.prank(bob); // even the recipient
        pay.cancelSchedule(id);
        vm.expectRevert(abi.encodeWithSelector(FlowPay.NotScheduleOwner.selector, id));
        vm.prank(owner); // even the contract owner
        pay.cancelSchedule(id);
        assertTrue(_active(id));
    }

    function test_Cancel_RevertsUnknown() public {
        vm.expectRevert(abi.encodeWithSelector(FlowPay.NotScheduleOwner.selector, 99));
        vm.prank(alice);
        pay.cancelSchedule(99);
    }

    function test_Cancel_RevertsAlreadyInactive() public {
        uint256 id = _create(1, 1e6, 0);
        vm.prank(alice);
        pay.cancelSchedule(id);
        vm.expectRevert(abi.encodeWithSelector(FlowPay.InactiveSchedule.selector, id));
        vm.prank(alice);
        pay.cancelSchedule(id);
    }

    function test_Cancel_RevertsAfterOnceExecuted() public {
        uint256 id = _create(0, 1e6, 0);
        pay.executeSchedule(id);
        vm.expectRevert(abi.encodeWithSelector(FlowPay.InactiveSchedule.selector, id));
        vm.prank(alice);
        pay.cancelSchedule(id);
    }

    function test_GetSchedule_UnknownReturnsDefaults() public view {
        (address o, address r, uint256 a,,,,,, bool act) = pay.getSchedule(777);
        assertEq(o, address(0));
        assertEq(r, address(0));
        assertEq(a, 0);
        assertFalse(act);
    }
}
