// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/ReputationManager.sol";

contract ReputationManagerTest is Test {
    ReputationManager rep;
    address owner = address(0x1);
    address factory = address(0x2);
    address supporter = address(0x3);

    function setUp() public {
        rep = new ReputationManager(owner);
        vm.prank(owner);
        rep.setFactory(factory);
    }

    // ------------------------------------------------------------
    // Test: factory bisa update skor per project dan total score
    // ------------------------------------------------------------
    function testUpdateScorePerProject() public {
        vm.startPrank(factory);
        rep.updateScore(supporter, 1, 100, 500); // 20% kontribusi
        rep.updateScore(supporter, 2, 150, 500); // 30% kontribusi
        vm.stopPrank();

        // cek skor per project
        uint256 score1 = rep.getProjectScore(1, supporter);
        uint256 score2 = rep.getProjectScore(2, supporter);

        // cek total agregat
        uint256 total = rep.getTotalScore(supporter);

        assertEq(score1, 100);
        assertEq(score2, 150);
        assertEq(total, 250);

        // cek tier masing-masing project
        ReputationManager.Tier tier1 = rep.getSupporterTier(1, supporter);
        ReputationManager.Tier tier2 = rep.getSupporterTier(2, supporter);

        assertEq(uint256(tier1), uint256(ReputationManager.Tier.Silver)); // 20%
        assertEq(uint256(tier2), uint256(ReputationManager.Tier.Gold));   // 30%
    }

    // ------------------------------------------------------------
    // Test: hanya factory yang boleh update score
    // ------------------------------------------------------------
    function testOnlyFactoryCanUpdate() public {
        vm.expectRevert("Not factory");
        rep.updateScore(supporter, 1, 10, 500);
    }

    // ------------------------------------------------------------
    // Test: hanya owner yang bisa setFactory
    // ------------------------------------------------------------
    function testSetFactoryOnlyOwner() public {
        vm.expectRevert(
            abi.encodeWithSelector(
                Ownable.OwnableUnauthorizedAccount.selector,
                address(this)
            )
        );
        rep.setFactory(address(0x9));
    }

    // ------------------------------------------------------------
    // Test: event ProjectScoreUpdated dan TotalScoreUpdated dipancarkan
    // ------------------------------------------------------------
    function testEventEmittedOnScoreUpdate() public {
        vm.startPrank(factory);

        vm.expectEmit(true, true, false, true);
        emit ReputationManager.ProjectScoreUpdated(1, supporter, 100);

        vm.expectEmit(true, true, false, true);
        emit ReputationManager.TotalScoreUpdated(supporter, 100);

        vm.expectEmit(true, true, false, true);
        emit ReputationManager.SupporterTierUpdated(1, supporter, ReputationManager.Tier.Silver);

        rep.updateScore(supporter, 1, 100, 500);

        vm.stopPrank();
    }

    // ------------------------------------------------------------
    // Test: tier berubah sesuai kontribusi kumulatif dalam 1 proyek
    // ------------------------------------------------------------
    function testTierUpgradesCorrectly() public {
        vm.startPrank(factory);

        // Awalnya 10% → Bronze
        rep.updateScore(supporter, 1, 50, 500);
        ReputationManager.Tier tier1 = rep.getSupporterTier(1, supporter);
        assertEq(uint256(tier1), uint256(ReputationManager.Tier.Bronze));

        // Tambah jadi total 25% → Silver
        rep.updateScore(supporter, 1, 75, 500);
        ReputationManager.Tier tier2 = rep.getSupporterTier(1, supporter);
        assertEq(uint256(tier2), uint256(ReputationManager.Tier.Silver));

        // Tambah lagi jadi total 35% → Gold
        rep.updateScore(supporter, 1, 50, 500);
        ReputationManager.Tier tier3 = rep.getSupporterTier(1, supporter);
        assertEq(uint256(tier3), uint256(ReputationManager.Tier.Gold));

        vm.stopPrank();
    }
}
