// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {FlowPay} from "../FlowPay.sol";
import {MockERC20} from "../test-helpers/MockERC20.sol";

contract FlowPayHandler is Test {
    FlowPay public pay;
    MockERC20 public usdc;

    address[3] public payers;
    address[3] public recipients;
    address public executor;

    uint256[] public ids;
    mapping(uint256 => uint256) public execCount;
    mapping(uint256 => uint256) public periodOf; // 0 for ONCE
    mapping(address => uint256) public expectedReceived; // by recipient
    mapping(uint256 => address) public savedRecipient;
    mapping(uint256 => uint256) public savedAmount;

    bool public oneAtATimeViolated;
    bool public onceViolated;
    bool public notDueViolated;
    bool public cancelBlockedByPause;
    bool public paidWrongAmountViolated;
    uint256 public remitTotal;

    constructor(FlowPay _pay, MockERC20 _usdc) {
        pay = _pay;
        usdc = _usdc;
        for (uint256 i = 0; i < 3; i++) {
            payers[i] = makeAddr(string.concat("payer", vm.toString(i)));
            recipients[i] = makeAddr(string.concat("recipient", vm.toString(i)));
            usdc.mint(payers[i], 1_000_000e6);
            vm.prank(payers[i]);
            usdc.approve(address(pay), type(uint256).max);
        }
        executor = makeAddr("executor");
    }

    function idsLength() external view returns (uint256) {
        return ids.length;
    }

    function create(uint256 p, uint256 r, uint256 amount, uint256 freq, uint256 startOffset) external {
        address payer = payers[p % 3];
        address rec = recipients[r % 3];
        amount = bound(amount, 1, 50e6);
        freq = bound(freq, 0, 2);
        startOffset = bound(startOffset, 0, 60 days);
        vm.prank(payer);
        try pay.createSchedule(rec, amount, uint8(freq), block.timestamp + startOffset, "l", "c") returns (uint256 id) {
            ids.push(id);
            periodOf[id] = freq == 0 ? 0 : (freq == 1 ? 7 days : 30 days);
            savedRecipient[id] = rec;
            savedAmount[id] = amount;
        } catch {}
    }

    function execute(uint256 idx) external {
        if (ids.length == 0) return;
        uint256 id = ids[idx % ids.length];
        (address o,, uint256 amt, uint8 f,, uint256 nextBefore,,, bool actBefore) = pay.getSchedule(id);
        address rec = savedRecipient[id];
        uint256 recBefore = usdc.balanceOf(rec);
        bool wasPaused = pay.paused();
        vm.prank(executor);
        try pay.executeSchedule(id) {
            if (wasPaused || !actBefore || block.timestamp < nextBefore) notDueViolated = true;
            execCount[id] += 1;
            expectedReceived[rec] += amt;
            if (usdc.balanceOf(rec) != recBefore + amt || amt != savedAmount[id]) paidWrongAmountViolated = true;
            (,,,,, uint256 nextAfter,,, bool actAfter) = pay.getSchedule(id);
            if (f == 0) {
                if (actAfter) onceViolated = true;
                if (execCount[id] > 1) onceViolated = true;
            } else {
                if (nextAfter != nextBefore + periodOf[id] || !actAfter) oneAtATimeViolated = true;
            }
            o; // silence
        } catch {
            // state must be unchanged on failure
            (,,,,, uint256 nextAfter,,, bool actAfter) = pay.getSchedule(id);
            if (nextAfter != nextBefore || actAfter != actBefore) oneAtATimeViolated = true;
        }
    }

    function cancel(uint256 idx) external {
        if (ids.length == 0) return;
        uint256 id = ids[idx % ids.length];
        (address o,,,,,,,, bool act) = pay.getSchedule(id);
        vm.prank(o);
        try pay.cancelSchedule(id) {} catch {
            if (act) cancelBlockedByPause = true; // active + creator => must succeed, paused or not
        }
    }

    function remit(uint256 p, uint256 r, uint256 amount) external {
        address payer = payers[p % 3];
        address rec = recipients[r % 3];
        amount = bound(amount, 1, 20e6);
        uint256 recBefore = usdc.balanceOf(rec);
        vm.prank(payer);
        try pay.sendRemittance(rec, amount, "NGN", "m") {
            expectedReceived[rec] += amount;
            remitTotal += amount;
            if (usdc.balanceOf(rec) != recBefore + amount) paidWrongAmountViolated = true;
        } catch {}
    }

    function warp(uint256 dt) external {
        skip(bound(dt, 0, 45 days));
    }

    function togglePause(bool p) external {
        address o = pay.owner();
        bool isPaused = pay.paused(); // read before prank (prank applies to next call only)
        if (p && !isPaused) {
            vm.prank(o);
            pay.pause();
        } else if (!p && isPaused) {
            vm.prank(o);
            pay.unpause();
        }
    }
}

contract FlowPayInvariantTest is Test {
    FlowPay internal pay;
    MockERC20 internal usdc;
    FlowPayHandler internal h;
    address internal owner = makeAddr("owner");

    function setUp() public {
        vm.warp(1_700_000_000);
        usdc = new MockERC20("Mock USDC", "USDC", 6);
        pay = new FlowPay(address(usdc), owner);
        h = new FlowPayHandler(pay, usdc);
        targetContract(address(h));
        bytes4[] memory sel = new bytes4[](6);
        sel[0] = h.create.selector;
        sel[1] = h.execute.selector;
        sel[2] = h.cancel.selector;
        sel[3] = h.remit.selector;
        sel[4] = h.warp.selector;
        sel[5] = h.togglePause.selector;
        targetSelector(FuzzSelector({addr: address(h), selectors: sel}));
    }

    /// S3: contract holds no USDC at rest.
    function invariant_ContractHoldsNoUsdc() public view {
        assertEq(usdc.balanceOf(address(pay)), 0);
    }

    /// S2: only saved recipients ever receive funds, exactly the executed/remitted amounts.
    function invariant_OnlySavedRecipientsReceiveExactAmounts() public view {
        uint256 total;
        for (uint256 i = 0; i < 3; i++) {
            address r = h.recipients(i);
            assertEq(usdc.balanceOf(r), h.expectedReceived(r));
            total += usdc.balanceOf(r);
        }
        // executor (third party caller) never receives anything
        assertEq(usdc.balanceOf(h.executor()), 0);
        // conservation: payers + recipients hold the entire supply
        uint256 payersSum;
        for (uint256 i = 0; i < 3; i++) {
            payersSum += usdc.balanceOf(h.payers(i));
        }
        assertEq(payersSum + total, usdc.totalSupply());
    }

    /// F3/S4: one period per execute, never before due, never while paused / inactive.
    function invariant_OnePeriodPerExecuteAndNeverEarly() public view {
        assertFalse(h.oneAtATimeViolated());
        assertFalse(h.notDueViolated());
        assertFalse(h.paidWrongAmountViolated());
    }

    /// F3: ONCE schedules deactivate after one execution and never pay twice.
    function invariant_OnceSchedulesDeactivate() public view {
        assertFalse(h.onceViolated());
        for (uint256 i = 0; i < h.idsLength(); i++) {
            uint256 id = h.ids(i);
            (,,, uint8 f,,,,, bool act) = pay.getSchedule(id);
            if (f == 0 && h.execCount(id) > 0) assertFalse(act);
            if (f == 0) assertLe(h.execCount(id), 1);
        }
    }

    /// S5: an active schedule can always be cancelled by its creator, paused or not.
    function invariant_CancelNeverBlockedByPause() public view {
        assertFalse(h.cancelBlockedByPause());
    }

    /// Stored recipient/amount never mutate.
    function invariant_RecipientAndAmountImmutable() public view {
        for (uint256 i = 0; i < h.idsLength(); i++) {
            uint256 id = h.ids(i);
            (, address r, uint256 a,,,,,,) = pay.getSchedule(id);
            assertEq(r, h.savedRecipient(id));
            assertEq(a, h.savedAmount(id));
        }
        assertEq(pay.nextScheduleId(), h.idsLength() + 1);
    }
}
