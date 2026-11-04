// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {FlowPayTestBase} from "./FlowPay.Base.t.sol";
import {FlowPay} from "../FlowPay.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Ownable2Step} from "@openzeppelin/contracts/access/Ownable2Step.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";

contract FlowPayRemitAdminTest is FlowPayTestBase {
    // ---------------- sendRemittance ----------------

    function test_Remit_MovesFundsDirectly() public {
        vm.prank(alice);
        pay.sendRemittance(bob, 100e6, "NGN", "for mum");
        assertEq(usdc.balanceOf(bob), 100e6);
        assertEq(usdc.balanceOf(alice), FUND - 100e6);
        assertEq(usdc.balanceOf(address(pay)), 0);
    }

    function test_Remit_EmitsRemittanceSent() public {
        vm.expectEmit(true, true, false, true, address(pay));
        emit FlowPay.RemittanceSent(alice, bob, 100e6, "NGN", "for mum");
        vm.prank(alice);
        pay.sendRemittance(bob, 100e6, "NGN", "for mum");
    }

    function test_Remit_AcceptsBoundaryLengths() public {
        vm.startPrank(alice);
        pay.sendRemittance(bob, 1, "ABC", "");
        pay.sendRemittance(bob, 1, "ABCDEFGH", new string(256));
        vm.stopPrank();
        assertEq(usdc.balanceOf(bob), 2);
    }

    function test_Remit_RevertsZeroRecipient() public {
        vm.expectRevert(abi.encodeWithSelector(FlowPay.InvalidRecipient.selector, address(0)));
        vm.prank(alice);
        pay.sendRemittance(address(0), 1, "NGN", "");
    }

    function test_Remit_RevertsSelfRecipient() public {
        vm.expectRevert(abi.encodeWithSelector(FlowPay.InvalidRecipient.selector, address(pay)));
        vm.prank(alice);
        pay.sendRemittance(address(pay), 1, "NGN", "");
    }

    function test_Remit_RevertsZeroAmount() public {
        vm.expectRevert(abi.encodeWithSelector(FlowPay.InvalidAmount.selector, 0));
        vm.prank(alice);
        pay.sendRemittance(bob, 0, "NGN", "");
    }

    function test_Remit_RevertsCorridorTooShort() public {
        vm.expectRevert(abi.encodeWithSelector(FlowPay.InvalidCorridorCodeLength.selector, 2, 3, 8));
        vm.prank(alice);
        pay.sendRemittance(bob, 1, "NG", "");
    }

    function test_Remit_RevertsCorridorTooLong() public {
        vm.expectRevert(abi.encodeWithSelector(FlowPay.InvalidCorridorCodeLength.selector, 9, 3, 8));
        vm.prank(alice);
        pay.sendRemittance(bob, 1, "ABCDEFGHI", "");
    }

    function test_Remit_RevertsMemoTooLong() public {
        string memory m = new string(257);
        vm.expectRevert(abi.encodeWithSelector(FlowPay.MemoTooLong.selector, 257, 256));
        vm.prank(alice);
        pay.sendRemittance(bob, 1, "NGN", m);
    }

    function test_Remit_RevertsWhenPaused() public {
        vm.prank(owner);
        pay.pause();
        vm.expectRevert(Pausable.EnforcedPause.selector);
        vm.prank(alice);
        pay.sendRemittance(bob, 1, "NGN", "");
    }

    function test_Remit_RevertsInsufficientBalance() public {
        vm.expectRevert();
        vm.prank(alice);
        pay.sendRemittance(bob, FUND + 1, "NGN", "");
        assertEq(usdc.balanceOf(bob), 0);
    }

    function test_Remit_RevertsWithoutAllowance() public {
        usdc.mint(carol, 10e6);
        vm.expectRevert();
        vm.prank(carol);
        pay.sendRemittance(bob, 1e6, "NGN", "");
    }

    // ---------------- admin ----------------

    function test_Pause_OwnerCanPauseAndUnpause() public {
        vm.expectEmit(false, false, false, true, address(pay));
        emit Pausable.Paused(owner);
        vm.prank(owner);
        pay.pause();
        assertTrue(pay.paused());

        vm.expectEmit(false, false, false, true, address(pay));
        emit Pausable.Unpaused(owner);
        vm.prank(owner);
        pay.unpause();
        assertFalse(pay.paused());
    }

    function test_Pause_RevertsForNonOwner() public {
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice));
        vm.prank(alice);
        pay.pause();
    }

    function test_Unpause_RevertsForNonOwner() public {
        vm.prank(owner);
        pay.pause();
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice));
        vm.prank(alice);
        pay.unpause();
    }

    function test_Pause_DoubleReverts() public {
        vm.prank(owner);
        pay.pause();
        vm.expectRevert(Pausable.EnforcedPause.selector);
        vm.prank(owner);
        pay.pause();
        vm.prank(owner);
        pay.unpause();
        vm.expectRevert(Pausable.ExpectedPause.selector);
        vm.prank(owner);
        pay.unpause();
    }

    function test_Renounce_AlwaysRevertsForOwner() public {
        vm.expectRevert(FlowPay.OwnershipRenunciationDisabled.selector);
        vm.prank(owner);
        pay.renounceOwnership();
        assertEq(pay.owner(), owner);
    }

    function test_Renounce_NonOwnerRevertsUnauthorized() public {
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice));
        vm.prank(alice);
        pay.renounceOwnership();
    }

    function test_Ownership_TwoStepHandover() public {
        vm.expectEmit(true, true, false, false, address(pay));
        emit Ownable2Step.OwnershipTransferStarted(owner, alice);
        vm.prank(owner);
        pay.transferOwnership(alice);
        assertEq(pay.owner(), owner);
        assertEq(pay.pendingOwner(), alice);

        vm.prank(alice);
        pay.acceptOwnership();
        assertEq(pay.owner(), alice);

        vm.prank(alice);
        pay.pause(); // new owner controls pause
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, owner));
        vm.prank(owner);
        pay.unpause();
    }

    function test_Ownership_AcceptByWrongAddressReverts() public {
        vm.prank(owner);
        pay.transferOwnership(alice);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, carol));
        vm.prank(carol);
        pay.acceptOwnership();
    }

    function test_Owner_CannotTouchSchedulesOrFunds() public {
        uint256 id = _create(1, 1e6, 0);
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(FlowPay.NotScheduleOwner.selector, id));
        pay.cancelSchedule(id);
    }

    function test_NoNativeValueAccepted() public {
        vm.deal(alice, 1 ether);
        vm.prank(alice);
        (bool ok,) = address(pay).call{value: 1}("");
        assertFalse(ok);
        vm.prank(alice);
        (ok,) = address(pay).call{value: 1}(abi.encodeCall(pay.executeSchedule, (1)));
        assertFalse(ok);
    }
}
