// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {FlowPayTestBase} from "./FlowPay.Base.t.sol";
import {FlowPay} from "../FlowPay.sol";

contract FlowPayFuzzTest is FlowPayTestBase {
    function testFuzz_Create_StoresInputs(uint256 amount, uint8 freq, uint256 start) public {
        amount = bound(amount, 1, type(uint96).max);
        freq = uint8(bound(freq, 0, 2));
        start = bound(start, 0, type(uint64).max);
        uint256 id = _create(freq, amount, start);
        (address o, address r, uint256 a, uint8 f, uint256 sd, uint256 ne,,, bool act) = pay.getSchedule(id);
        uint256 expectedStart = start < block.timestamp ? block.timestamp : start;
        assertEq(o, alice);
        assertEq(r, bob);
        assertEq(a, amount);
        assertEq(f, freq);
        assertEq(sd, expectedStart);
        assertEq(ne, expectedStart);
        assertTrue(act);
    }

    function testFuzz_Create_RevertsAmountOverUint96(uint256 amount) public {
        amount = bound(amount, uint256(type(uint96).max) + 1, type(uint256).max);
        vm.expectRevert(abi.encodeWithSelector(FlowPay.InvalidAmount.selector, amount));
        vm.prank(alice);
        pay.createSchedule(bob, amount, 0, 0, "", "");
    }

    function testFuzz_Create_RevertsFrequencyAbove2(uint8 freq) public {
        freq = uint8(bound(freq, 3, type(uint8).max));
        vm.expectRevert(abi.encodeWithSelector(FlowPay.InvalidFrequency.selector, freq));
        vm.prank(alice);
        pay.createSchedule(bob, 1, freq, 0, "", "");
    }

    function testFuzz_Create_RevertsStartOverUint64(uint256 start) public {
        start = bound(start, uint256(type(uint64).max) + 1, type(uint256).max);
        vm.expectRevert(abi.encodeWithSelector(FlowPay.TimestampOutOfRange.selector, start));
        vm.prank(alice);
        pay.createSchedule(bob, 1, 0, start, "", "");
    }

    function testFuzz_Create_TextLengthBoundary(uint256 labelLen, uint256 catLen) public {
        labelLen = bound(labelLen, 0, 200);
        catLen = bound(catLen, 0, 200);
        string memory l = new string(labelLen);
        string memory c = new string(catLen);
        vm.prank(alice);
        if (labelLen > 64) {
            vm.expectRevert(abi.encodeWithSelector(FlowPay.LabelTooLong.selector, labelLen, 64));
        } else if (catLen > 32) {
            vm.expectRevert(abi.encodeWithSelector(FlowPay.CategoryTooLong.selector, catLen, 32));
        }
        pay.createSchedule(bob, 1, 0, 0, l, c);
    }

    function testFuzz_Execute_BeforeDueReverts(uint256 delay, uint256 early) public {
        delay = bound(delay, 1, 365 days);
        uint256 start = block.timestamp + delay;
        uint256 id = _create(1, 1e6, start);
        early = bound(early, 0, delay - 1);
        vm.warp(block.timestamp + early);
        vm.expectRevert(abi.encodeWithSelector(FlowPay.ScheduleNotDue.selector, id, start));
        pay.executeSchedule(id);
        assertEq(usdc.balanceOf(bob), 0);
    }

    /// Late catch-up: after `late` seconds, exactly floor(late/period)+1 executions are possible.
    function testFuzz_Execute_CatchUpCountMatchesElapsedPeriods(uint8 freq, uint256 late, uint256 amount) public {
        freq = uint8(bound(freq, 1, 2));
        late = bound(late, 0, 3650 days);
        amount = bound(amount, 1, 100e6);
        uint256 period = freq == 1 ? WEEK : MONTH;
        uint256 start = block.timestamp;
        uint256 id = _create(freq, amount, 0);
        usdc.mint(alice, amount * 600); // ample funds
        skip(late);

        uint256 expected = late / period + 1;
        for (uint256 i = 0; i < expected; i++) {
            pay.executeSchedule(id);
            assertEq(_next(id), start + (i + 1) * period);
        }
        assertEq(usdc.balanceOf(bob), expected * amount);
        vm.expectRevert(abi.encodeWithSelector(FlowPay.ScheduleNotDue.selector, id, start + expected * period));
        pay.executeSchedule(id);
    }

    function testFuzz_Execute_ConservesBalances(uint256 amount, address executor) public {
        amount = bound(amount, 1, FUND);
        vm.assume(executor != address(pay));
        uint256 id = _create(0, amount, 0);
        uint256 total = usdc.totalSupply();
        vm.prank(executor);
        pay.executeSchedule(id);
        assertEq(usdc.balanceOf(alice) + usdc.balanceOf(bob), total);
        assertEq(usdc.balanceOf(bob), amount);
        assertEq(usdc.balanceOf(address(pay)), 0);
        if (executor != alice && executor != bob) assertEq(usdc.balanceOf(executor), 0);
    }

    function testFuzz_Execute_OnlyOwnerCanBeCharged(address other, uint256 amount) public {
        amount = bound(amount, 1, FUND);
        vm.assume(other != alice && other != bob && other != address(0) && other != address(pay));
        usdc.mint(other, FUND);
        vm.prank(other);
        usdc.approve(address(pay), type(uint256).max);
        uint256 id = _create(0, amount, 0);
        pay.executeSchedule(id);
        assertEq(usdc.balanceOf(other), FUND); // untouched, even if approved
    }

    function testFuzz_Remit_ConservesFunds(address to, uint256 amount, uint256 cLen, uint256 mLen) public {
        vm.assume(to != address(0) && to != address(pay) && to != alice);
        amount = bound(amount, 1, FUND);
        cLen = bound(cLen, 3, 8);
        mLen = bound(mLen, 0, 256);
        vm.prank(alice);
        pay.sendRemittance(to, amount, string(new bytes(cLen)), string(new bytes(mLen)));
        assertEq(usdc.balanceOf(to), amount);
        assertEq(usdc.balanceOf(alice), FUND - amount);
        assertEq(usdc.balanceOf(address(pay)), 0);
    }

    function testFuzz_Remit_CorridorLengthBoundary(uint256 cLen) public {
        cLen = bound(cLen, 0, 40);
        string memory c = string(new bytes(cLen));
        vm.prank(alice);
        if (cLen < 3 || cLen > 8) {
            vm.expectRevert(abi.encodeWithSelector(FlowPay.InvalidCorridorCodeLength.selector, cLen, 3, 8));
        }
        pay.sendRemittance(bob, 1, c, "");
    }

    function testFuzz_Remit_MemoLengthBoundary(uint256 mLen) public {
        mLen = bound(mLen, 0, 600);
        vm.prank(alice);
        if (mLen > 256) {
            vm.expectRevert(abi.encodeWithSelector(FlowPay.MemoTooLong.selector, mLen, 256));
        }
        pay.sendRemittance(bob, 1, "NGN", new string(mLen));
    }

    function testFuzz_Cancel_OnlyCreator(address caller) public {
        vm.assume(caller != alice);
        uint256 id = _create(1, 1e6, 0);
        vm.expectRevert(abi.encodeWithSelector(FlowPay.NotScheduleOwner.selector, id));
        vm.prank(caller);
        pay.cancelSchedule(id);
        assertTrue(_active(id));
    }
}
