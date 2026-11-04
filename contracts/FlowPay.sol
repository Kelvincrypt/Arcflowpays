// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Ownable2Step} from "@openzeppelin/contracts/access/Ownable2Step.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

/// @title FlowPay
/// @notice Noncustodial USDC schedules and remittances, intended for Arc Mainnet (5042).
/// @dev Uses OpenZeppelin Contracts 5.1.0 and the project's Solidity 0.8.28 compiler.
///      Amounts are raw USDC units (6 decimals). No native-token payments are accepted.
///      Tokens sent directly to this contract cannot be recovered.
contract FlowPay is Pausable, Ownable2Step, ReentrancyGuard {
    using SafeERC20 for IERC20;

    struct Schedule {
        address owner;
        address recipient;
        uint96 amount;
        uint8 frequency;
        bool active;
        uint64 startDate;
        uint64 nextExecution;
        string label;
        string category;
    }

    IERC20 public immutable USDC;
    uint256 public nextScheduleId = 1;
    mapping(uint256 => Schedule) public schedules;
    mapping(address => uint256) private _scheduleCount;

    error InvalidUSDC(address usdc);
    error InvalidRecipient(address recipient);
    error InvalidAmount(uint256 amount);
    error InvalidFrequency(uint8 frequency);
    error TimestampOutOfRange(uint256 timestamp);
    error LabelTooLong(uint256 supplied, uint256 maximum);
    error CategoryTooLong(uint256 supplied, uint256 maximum);
    error InvalidCorridorCodeLength(uint256 supplied, uint256 minimum, uint256 maximum);
    error MemoTooLong(uint256 supplied, uint256 maximum);
    error UnknownSchedule(uint256 scheduleId);
    error InactiveSchedule(uint256 scheduleId);
    error ScheduleNotDue(uint256 scheduleId, uint256 nextExecution);
    error NotScheduleOwner(uint256 scheduleId);
    error OwnershipRenunciationDisabled();

    event ScheduleCreated(
        uint256 indexed scheduleId,
        address indexed owner,
        address recipient,
        uint256 amount
    );
    event ScheduleExecuted(uint256 indexed scheduleId, uint256 amount);
    event ScheduleCancelled(uint256 indexed scheduleId);
    event RemittanceSent(
        address indexed sender,
        address indexed recipient,
        uint256 amount,
        string corridorCode,
        string memo
    );

    /// @param usdc ERC-20 USDC address; intended Arc address is
    ///             0x3600000000000000000000000000000000000000.
    /// @param initialOwner Administrator permitted to pause and unpause only.
    constructor(address usdc, address initialOwner) Ownable(initialOwner) {
        if (usdc == address(0) || usdc.code.length == 0) revert InvalidUSDC(usdc);
        USDC = IERC20(usdc);
    }

    /// @notice Creates an instruction without moving funds or checking allowance.
    /// @dev Frequency: 0 = once, 1 = 7 days, 2 = 30 days.
    ///      Text limits are byte lengths, not character counts.
    function createSchedule(
        address recipient,
        uint256 amount,
        uint8 frequency,
        uint256 startDate,
        string calldata label,
        string calldata category
    ) external whenNotPaused returns (uint256 scheduleId) {
        _validateRecipient(recipient);
        if (amount == 0 || amount > type(uint96).max) revert InvalidAmount(amount);
        if (frequency > 2) revert InvalidFrequency(frequency);
        if (bytes(label).length > 64) revert LabelTooLong(bytes(label).length, 64);
        if (bytes(category).length > 32) revert CategoryTooLong(bytes(category).length, 32);

        uint256 effectiveStart = startDate < block.timestamp ? block.timestamp : startDate;
        if (effectiveStart > type(uint64).max) revert TimestampOutOfRange(effectiveStart);

        scheduleId = nextScheduleId;
        nextScheduleId += 1;
        Schedule storage schedule = schedules[scheduleId];
        schedule.owner = msg.sender;
        schedule.recipient = recipient;
        schedule.amount = uint96(amount);
        schedule.frequency = frequency;
        schedule.active = true;
        schedule.startDate = uint64(effectiveStart);
        schedule.nextExecution = uint64(effectiveStart);
        schedule.label = label;
        schedule.category = category;
        _scheduleCount[msg.sender] += 1;

        emit ScheduleCreated(scheduleId, msg.sender, recipient, amount);
    }

    /// @notice Anyone may pay one due installment to the saved recipient.
    /// @dev Late recurring schedules catch up one period per call, never skipping periods.
    ///      All state changes and the event roll back if the transfer fails.
    function executeSchedule(uint256 scheduleId) external whenNotPaused nonReentrant {
        Schedule storage schedule = schedules[scheduleId];
        if (schedule.owner == address(0)) revert UnknownSchedule(scheduleId);
        if (!schedule.active) revert InactiveSchedule(scheduleId);
        if (block.timestamp < schedule.nextExecution) {
            revert ScheduleNotDue(scheduleId, schedule.nextExecution);
        }

        if (schedule.frequency == 0) {
            schedule.active = false;
        } else {
            uint64 period = schedule.frequency == 1 ? uint64(7 days) : uint64(30 days);
            // Checked uint64 arithmetic prevents timestamp wraparound.
            schedule.nextExecution += period;
        }

        emit ScheduleExecuted(scheduleId, schedule.amount);
        USDC.safeTransferFrom(schedule.owner, schedule.recipient, schedule.amount);
    }

    /// @notice Cancels the caller's active schedule, including while paused.
    function cancelSchedule(uint256 scheduleId) external {
        Schedule storage schedule = schedules[scheduleId];
        if (schedule.owner != msg.sender) revert NotScheduleOwner(scheduleId);
        if (!schedule.active) revert InactiveSchedule(scheduleId);
        schedule.active = false;
        emit ScheduleCancelled(scheduleId);
    }

    /// @notice Transfers directly from the caller; corridor and memo are public event data.
    function sendRemittance(
        address recipient,
        uint256 amount,
        string calldata corridorCode,
        string calldata memo
    ) external whenNotPaused nonReentrant {
        _validateRecipient(recipient);
        if (amount == 0) revert InvalidAmount(amount);
        uint256 corridorLength = bytes(corridorCode).length;
        if (corridorLength < 3 || corridorLength > 8) revert InvalidCorridorCodeLength(corridorLength, 3, 8);
        if (bytes(memo).length > 256) revert MemoTooLong(bytes(memo).length, 256);

        emit RemittanceSent(msg.sender, recipient, amount, corridorCode, memo);
        USDC.safeTransferFrom(msg.sender, recipient, amount);
    }

    /// @notice Returns the frontend's original flat tuple, widening packed integers.
    /// @dev An unknown ID returns the mapping's default (zero/empty) values.
    function getSchedule(uint256 scheduleId)
        external
        view
        returns (
            address owner,
            address recipient,
            uint256 amount,
            uint8 frequency,
            uint256 startDate,
            uint256 nextExecution,
            string memory label,
            string memory category,
            bool active
        )
    {
        Schedule storage schedule = schedules[scheduleId];
        return (
            schedule.owner,
            schedule.recipient,
            schedule.amount,
            schedule.frequency,
            schedule.startDate,
            schedule.nextExecution,
            schedule.label,
            schedule.category,
            schedule.active
        );
    }

    /// @notice Number of schedules ever created by this owner, including inactive ones.
    function scheduleCount(address owner) external view returns (uint256) {
        return _scheduleCount[owner];
    }

    function pause() public onlyOwner {
        _pause();
    }

    function unpause() public onlyOwner {
        _unpause();
    }

    /// @notice Renunciation is disabled so pause administration cannot be abandoned.
    function renounceOwnership() public override onlyOwner {
        revert OwnershipRenunciationDisabled();
    }

    function _validateRecipient(address recipient) private view {
        if (recipient == address(0) || recipient == address(this)) {
            revert InvalidRecipient(recipient);
        }
    }
}
