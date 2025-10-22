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
        // deploy contract dan set factory
        rep = new ReputationManager(owner);
        vm.prank(owner);
        rep.setFactory(factory);
    }

    // ------------------------------------------------------------
    // Test: factory bisa update skor per project
    // ------------------------------------------------------------
    function testUpdateScorePerProject() public {
        vm.startPrank(factory);
        rep.updateScore(supporter, 1, 100); // projectId 1
        rep.updateScore(supporter, 2, 50);  // projectId 2
        vm.stopPrank();

        // cek nilai tiap project
        uint256 score1 = rep.getProjectScore(1, supporter);
        uint256 score2 = rep.getProjectScore(2, supporter);

        // cek total agregat
        uint256 total = rep.getTotalScore(supporter);

        assertEq(score1, 100);
        assertEq(score2, 50);
        assertEq(total, 150);
    }

    // ------------------------------------------------------------
    // Test: hanya factory yang boleh update
    // ------------------------------------------------------------
    function testOnlyFactoryCanUpdate() public {
        vm.expectRevert("Not factory");
        rep.updateScore(supporter, 1, 10);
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
    // Test: event emit setelah updateScore
    // ------------------------------------------------------------
    function testEventEmittedOnScoreUpdate() public {
        vm.startPrank(factory);

        vm.expectEmit(true, true, false, true);
        emit ReputationManager.ProjectScoreUpdated(1, supporter, 100);

        vm.expectEmit(true, true, false, true);
        emit ReputationManager.TotalScoreUpdated(supporter, 100);

        rep.updateScore(supporter, 1, 100);

        vm.stopPrank();
    }
}
