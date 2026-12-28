// SPDX-License-Identifier: AGPL-3.0-only
pragma solidity 0.8.39;

import {HousePoolAsyncTestBase} from "../packages/perps/test/perps/shared/HousePoolTestBase.sol";
import {TrancheVault} from "@plether/perps/TrancheVault.sol";

/// @dev Local test helper only. The fixture grants this operator access to two mock deposits.
contract ReplayOperator {

    TrancheVault public immutable vault;
    address public immutable holder;
    uint256 public immutable older;
    uint256 public immutable newer;
    uint256[2][2] public observations;

    constructor(
        TrancheVault v,
        address owner,
        uint256 a,
        uint256 b
    ) {
        vault = v;
        holder = owner;
        older = a;
        newer = b;
    }

    function replay(
        bool olderFirst
    ) external {
        _claim(olderFirst ? older : newer);
        _observe(0);
        _claim(olderFirst ? newer : older);
        _observe(1);
        _claim(newer);
    }

    function _claim(
        uint256 requestId
    ) private {
        vault.claimDeposit(requestId, 30e6, holder, holder);
    }

    function _observe(
        uint256 i
    ) private {
        observations[i][0] = vault.claimableDepositRequest(older, holder);
        observations[i][1] = vault.claimableDepositRequest(newer, holder);
    }

}

contract IndexingStateTest is HousePoolAsyncTestBase {

    address private constant HOLDER = address(0xA11CE);

    function _initialJuniorDeposit() internal pure override returns (uint256) {
        return 0;
    }

    function _initialSeniorDeposit() internal pure override returns (uint256) {
        return 0;
    }

    function test_ExportLocalIndexingState() public {
        uint256 a = _requestAsyncDeposit(juniorVault, HOLDER, 100e6);
        _settleAsyncRequest(a, true);
        uint256 b = _requestAsyncDeposit(juniorVault, HOLDER, 100e6);
        _settleAsyncRequest(b, true);
        assertLt(a, b);
        assertEq(juniorVault.claimableDepositRequest(a, HOLDER), 100e6);
        assertEq(juniorVault.claimableDepositRequest(b, HOLDER), 100e6);
        assertEq(juniorVault.balanceOf(HOLDER), 0);

        ReplayOperator helper = new ReplayOperator(juniorVault, HOLDER, a, b);
        vm.prank(HOLDER);
        juniorVault.setOperator(address(helper), true);

        vm.serializeAddress("fixture", "vault", address(juniorVault));
        vm.serializeAddress("fixture", "holder", HOLDER);
        vm.serializeAddress("fixture", "operator", address(helper));
        vm.serializeUint("fixture", "older", a);
        vm.serializeUint("fixture", "newer", b);
        vm.writeJson(vm.serializeUint("fixture", "timestamp", block.timestamp), "artifacts/epochweft/fixture.json");
        vm.dumpState("artifacts/epochweft/alloc.json");

        helper.replay(false);
        assertEq(helper.observations(0, 0), 100e6);
        assertEq(helper.observations(0, 1), 70e6);
        assertEq(helper.observations(1, 0), 70e6);
        assertEq(helper.observations(1, 1), 70e6);
        assertEq(juniorVault.claimableDepositRequest(a, HOLDER), 70e6);
        assertEq(juniorVault.claimableDepositRequest(b, HOLDER), 40e6);
        assertEq(juniorVault.balanceOf(HOLDER), 90e9);
    }

}
