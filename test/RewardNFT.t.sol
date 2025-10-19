// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/RewardNFT.sol";

contract RewardNFTTest is Test {
    RewardNFT rewardNFT;
    address owner = address(0x1);
    address minter = address(0x2);
    address supporter = address(0x3);

    function setUp() public {
        rewardNFT = new RewardNFT("CreatiFi Soulbound", "CFI", owner);
        vm.startPrank(owner);
        rewardNFT.setMinter(minter, true);
        vm.stopPrank();
    }

    function testMintByAuthorizedMinter() public {
        vm.startPrank(minter);
        rewardNFT.mintSupportNFT(supporter, "ipfs://QmPoster1");
        vm.stopPrank();

        assertEq(rewardNFT.balanceOf(supporter), 1);
        assertEq(rewardNFT.ownerOf(0), supporter);
    }

    function testUnauthorizedMinterReverts() public {
        vm.expectRevert("Not authorized to mint");
        rewardNFT.mintSupportNFT(supporter, "ipfs://QmPoster2");
    }

    function testSoulboundCannotTransfer() public {
        // mint dulu
        vm.startPrank(minter);
        rewardNFT.mintSupportNFT(supporter, "ipfs://QmPoster3");
        vm.stopPrank();

        // coba transfer NFT (harus gagal)
        vm.startPrank(supporter);
        vm.expectRevert("Soulbound: non-transferable");
        rewardNFT.transferFrom(supporter, owner, 0);
        vm.stopPrank();
    }
}
