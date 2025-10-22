// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/RewardNFT.sol";

contract RewardNFTTest is Test {
    RewardNFT rewardNFT;
    address owner = address(0x1);
    address minter = address(0x2);
    address supporter = address(0x3);
    address anotherSupporter = address(0x4);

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
        assertEq(rewardNFT.tokenURI(0), "ipfs://QmPoster1");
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

    // Test safeTransferFrom juga harus gagal
    function testSoulboundCannotSafeTransfer() public {
        vm.startPrank(minter);
        rewardNFT.mintSupportNFT(supporter, "ipfs://QmPoster4");
        vm.stopPrank();

        vm.startPrank(supporter);
        vm.expectRevert("Soulbound: non-transferable");
        rewardNFT.safeTransferFrom(supporter, owner, 0);
        vm.stopPrank();
    }

    // Test approve juga harus gagal karena tidak bisa transfer
    function testSoulboundCannotApprove() public {
        vm.startPrank(minter);
        rewardNFT.mintSupportNFT(supporter, "ipfs://QmPoster5");
        vm.stopPrank();

        vm.startPrank(supporter);
        rewardNFT.approve(owner, 0); // approve berhasil
        vm.stopPrank();

        // tapi transfer tetap gagal
        vm.startPrank(owner);
        vm.expectRevert("Soulbound: non-transferable");
        rewardNFT.transferFrom(supporter, owner, 0);
        vm.stopPrank();
    }

    // Test setApprovalForAll + transfer harus gagal
    function testSoulboundCannotTransferWithApprovalForAll() public {
        vm.startPrank(minter);
        rewardNFT.mintSupportNFT(supporter, "ipfs://QmPoster6");
        vm.stopPrank();

        vm.startPrank(supporter);
        rewardNFT.setApprovalForAll(owner, true);
        vm.stopPrank();

        vm.startPrank(owner);
        vm.expectRevert("Soulbound: non-transferable");
        rewardNFT.transferFrom(supporter, anotherSupporter, 0);
        vm.stopPrank();
    }

    // Test owner bisa add/remove minter
    function testOwnerCanSetMinter() public {
        address newMinter = address(0x5);
        
        vm.startPrank(owner);
        rewardNFT.setMinter(newMinter, true);
        vm.stopPrank();

        assertTrue(rewardNFT.minters(newMinter));

        // new minter bisa mint
        vm.startPrank(newMinter);
        rewardNFT.mintSupportNFT(supporter, "ipfs://QmPoster7");
        vm.stopPrank();

        assertEq(rewardNFT.balanceOf(supporter), 1);
    }

    // Test owner bisa revoke minter
    function testOwnerCanRevokeMinter() public {
        vm.startPrank(owner);
        rewardNFT.setMinter(minter, false);
        vm.stopPrank();

        assertFalse(rewardNFT.minters(minter));

        // minter tidak bisa mint lagi
        vm.startPrank(minter);
        vm.expectRevert("Not authorized to mint");
        rewardNFT.mintSupportNFT(supporter, "ipfs://QmPoster8");
        vm.stopPrank();
    }

    // Test non-owner tidak bisa set minter
    function testNonOwnerCannotSetMinter() public {
        vm.startPrank(supporter);
        vm.expectRevert();
        rewardNFT.setMinter(address(0x6), true);
        vm.stopPrank();
    }

    // Test multiple mints ke address yang sama
    function testMultipleMintsSameAddress() public {
        vm.startPrank(minter);
        rewardNFT.mintSupportNFT(supporter, "ipfs://QmPoster9");
        rewardNFT.mintSupportNFT(supporter, "ipfs://QmPoster10");
        rewardNFT.mintSupportNFT(supporter, "ipfs://QmPoster11");
        vm.stopPrank();

        assertEq(rewardNFT.balanceOf(supporter), 3);
        assertEq(rewardNFT.ownerOf(0), supporter);
        assertEq(rewardNFT.ownerOf(1), supporter);
        assertEq(rewardNFT.ownerOf(2), supporter);
    }

    // Test tokenId increment
    function testTokenIdIncrement() public {
        vm.startPrank(minter);
        rewardNFT.mintSupportNFT(supporter, "ipfs://QmPoster12");
        assertEq(rewardNFT.nextTokenId(), 1);
        
        rewardNFT.mintSupportNFT(anotherSupporter, "ipfs://QmPoster13");
        assertEq(rewardNFT.nextTokenId(), 2);
        vm.stopPrank();

        assertEq(rewardNFT.ownerOf(0), supporter);
        assertEq(rewardNFT.ownerOf(1), anotherSupporter);
    }

    // Test enumerable functions
    function testTotalSupply() public {
        vm.startPrank(minter);
        rewardNFT.mintSupportNFT(supporter, "ipfs://QmPoster14");
        rewardNFT.mintSupportNFT(anotherSupporter, "ipfs://QmPoster15");
        vm.stopPrank();

        assertEq(rewardNFT.totalSupply(), 2);
    }

    function testTokenByIndex() public {
        vm.startPrank(minter);
        rewardNFT.mintSupportNFT(supporter, "ipfs://QmPoster16");
        rewardNFT.mintSupportNFT(anotherSupporter, "ipfs://QmPoster17");
        vm.stopPrank();

        assertEq(rewardNFT.tokenByIndex(0), 0);
        assertEq(rewardNFT.tokenByIndex(1), 1);
    }

    function testTokenOfOwnerByIndex() public {
        vm.startPrank(minter);
        rewardNFT.mintSupportNFT(supporter, "ipfs://QmPoster18");
        rewardNFT.mintSupportNFT(supporter, "ipfs://QmPoster19");
        rewardNFT.mintSupportNFT(anotherSupporter, "ipfs://QmPoster20");
        vm.stopPrank();

        assertEq(rewardNFT.tokenOfOwnerByIndex(supporter, 0), 0);
        assertEq(rewardNFT.tokenOfOwnerByIndex(supporter, 1), 1);
        assertEq(rewardNFT.tokenOfOwnerByIndex(anotherSupporter, 0), 2);
    }

    // Test supportsInterface
    function testSupportsInterface() public {
        // ERC721
        assertTrue(rewardNFT.supportsInterface(0x80ac58cd));
        // ERC721Metadata
        assertTrue(rewardNFT.supportsInterface(0x5b5e139f));
        // ERC721Enumerable
        assertTrue(rewardNFT.supportsInterface(0x780e9d63));
    }
}