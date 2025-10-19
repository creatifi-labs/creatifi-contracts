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

    function testUpdateScoreFromFactory() public {
        vm.prank(factory);
        rep.updateScore(supporter, 100);

        assertEq(rep.getScore(supporter), 100);

        vm.prank(factory);
        rep.updateScore(supporter, 50);

        assertEq(rep.getScore(supporter), 150);
    }

    function testOnlyFactoryCanUpdate() public {
        vm.expectRevert("Not factory");
        rep.updateScore(supporter, 10);
    }

    function testFactorySetterOnlyOwner() public {
    vm.expectRevert(
        abi.encodeWithSelector(
            Ownable.OwnableUnauthorizedAccount.selector,
            address(this)
        )
    );
    rep.setFactory(address(0x9));
    }
}
