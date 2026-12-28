// SPDX-License-Identifier: AGPL-3.0-only
pragma solidity 0.8.39;

import {HousePoolAsyncTestBase} from "../packages/perps/test/perps/shared/HousePoolTestBase.sol";
import {TrancheVault} from "@plether/perps/TrancheVault.sol";
import {Vm} from "forge-std/Vm.sol";

contract BatchClaimOperator {

    function claimTwo(
        TrancheVault vault,
        address c,
        uint256 first,
        uint256 second,
        uint256 amount
    ) external returns (uint256 leftFirst, uint256 leftSecond, uint256 out1, uint256 out2) {
        out1 = vault.claimDeposit(first, amount, c, c);
        leftFirst = vault.claimableDepositRequest(first, c);
        leftSecond = vault.claimableDepositRequest(second, c);
        out2 = vault.claimDeposit(second, amount, c, c);
    }

}

/// @notice Run from the repository root with:
/// FOUNDRY_TEST=followup forge test --match-test test_BatchAttributionReverseEpochOrder -vvvv
contract BatchAttributionTest is HousePoolAsyncTestBase {

    address private constant HOLDER = address(0xA11CE);
    bytes32 private constant DEPOSIT_EVENT = keccak256("Deposit(address,address,uint256,uint256)");
    bytes32 private constant LEGACY_EVENT = keccak256("DepositSharesClaimed(address,uint256,uint256,uint256)");
    bytes32 private constant ASYNC_EVENT =
        keccak256("AsyncDepositSharesClaimed(address,address,uint256,uint256,uint256)");

    function _initialJuniorDeposit() internal pure override returns (uint256) {
        return 0;
    }

    function _initialSeniorDeposit() internal pure override returns (uint256) {
        return 0;
    }

    function test_BatchAttributionReverseEpochOrder() public {
        uint256 older = _requestAsyncDeposit(juniorVault, HOLDER, 100e6);
        _settleAsyncRequest(older, true);
        uint256 newer = _requestAsyncDeposit(juniorVault, HOLDER, 100e6);
        _settleAsyncRequest(newer, true);
        assertGt(newer, older);
        assertEq(juniorVault.controllerDepositHead(HOLDER), older);
        assertEq(juniorVault.claimableDepositRequest(older, HOLDER), 100e6);
        assertEq(juniorVault.claimableDepositRequest(newer, HOLDER), 100e6);

        BatchClaimOperator helper = new BatchClaimOperator();
        vm.prank(HOLDER);
        juniorVault.setOperator(address(helper), true);
        assertEq(juniorVault.balanceOf(HOLDER), 0);
        vm.recordLogs();
        (uint256 leftNew, uint256 leftOld, uint256 out1, uint256 out2) =
            helper.claimTwo(juniorVault, HOLDER, newer, older, 30e6);
        Vm.Log[] memory logs = vm.getRecordedLogs();
        assertEq(leftNew, 70e6);
        assertEq(leftOld, 100e6);
        assertEq(juniorVault.claimableDepositRequest(newer, HOLDER), 70e6);
        assertEq(juniorVault.claimableDepositRequest(older, HOLDER), 70e6);
        assertEq(juniorVault.balanceOf(HOLDER), out1 + out2);
        assertEq(out1, out2);
        assertGt(out1, 0);
        _checkLogs(logs, newer, older, out1);
    }

    // Check each event stream independently. Other events can occur in between.
    function _checkLogs(
        Vm.Log[] memory entries,
        uint256 newer,
        uint256 older,
        uint256 output
    ) private view {
        uint256 deposits;
        uint256 legacy;
        uint256 details;
        bytes32 holder = bytes32(uint256(uint160(HOLDER)));
        bytes memory expectedData = abi.encode(uint256(30e6), output);
        for (uint256 i; i < entries.length; ++i) {
            Vm.Log memory e = entries[i];
            if (e.emitter != address(juniorVault) || e.topics.length == 0) {
                continue;
            }
            bytes32 kind = e.topics[0];
            if (kind != DEPOSIT_EVENT && kind != LEGACY_EVENT && kind != ASYNC_EVENT) {
                continue;
            }

            assertEq(e.topics[1], holder);
            assertEq(e.data, expectedData);
            if (kind == DEPOSIT_EVENT) {
                assertEq(e.topics.length, 3);
                assertEq(e.topics[2], holder);
                ++deposits;
            } else if (kind == LEGACY_EVENT) {
                assertEq(e.topics.length, 3);
                assertEq(uint256(e.topics[2]), legacy == 0 ? newer : older);
                ++legacy;
            } else {
                assertEq(e.topics.length, 4);
                assertEq(e.topics[2], holder);
                assertEq(uint256(e.topics[3]), details == 0 ? newer : older);
                ++details;
            }
        }
        assertEq(deposits, 2);
        assertEq(legacy, 2);
        assertEq(details, 2);
    }

}
