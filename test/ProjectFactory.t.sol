// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/ProjectFactory.sol";
import "../src/RewardNFT.sol";
import "../src/ReputationManager.sol";

contract ProjectFactoryTest is Test {
    ProjectFactory factory;
    RewardNFT rewardNFT;
    ReputationManager reputationManager;

    address owner = address(0x1);
    address creator = address(0x2);
    address supporter = address(0x3);

    function setUp() public {
        // Deploy semua kontrak
        rewardNFT = new RewardNFT("CreatiFi NFT", "CFI", owner);
        reputationManager = new ReputationManager(owner);

        // Deploy factory dan link ke dua kontrak di atas
        factory = new ProjectFactory(address(rewardNFT), address(reputationManager), owner);

        // set factory sebagai minter NFT
        vm.prank(owner);
        rewardNFT.setMinter(address(factory), true);

        // set factory sebagai pengelola reputasi
        vm.prank(owner);
        reputationManager.setFactory(address(factory));
    }

    function testCreateProject() public {
        vm.startPrank(creator);
        factory.createProject("Film Indie", 1 ether);
        vm.stopPrank();

        (address pCreator,, uint256 target,, bool completed) = factory.getProject(1);
        assertEq(pCreator, creator);
        assertEq(target, 1 ether);
        assertEq(completed, false);
    }

    function testSupportProjectAndMintNFT() public {
        // Buat proyek dulu
        vm.prank(creator);
        factory.createProject("Film Indie", 1 ether);

        // Support proyek
        vm.deal(supporter, 2 ether);
        vm.startPrank(supporter);
        factory.supportProject{value: 0.5 ether}(1, "ipfs://QmPoster123");
        vm.stopPrank();

        // Cek saldo terkumpul
        (, , , uint256 totalRaised, ) = factory.getProject(1);
        assertEq(totalRaised, 0.5 ether);

        // Cek NFT soulbound berhasil dibuat
        assertEq(rewardNFT.balanceOf(supporter), 1);

        // Coba transfer NFT harus gagal (karena soulbound)
        vm.startPrank(supporter);
        vm.expectRevert("Soulbound: non-transferable");
        rewardNFT.transferFrom(supporter, creator, 0);
        vm.stopPrank();
    }

    function testWithdrawFunds() public {
        // Buat proyek
        vm.prank(creator);
        factory.createProject("Short Film", 1 ether);

        // Support sampai target
        vm.deal(supporter, 2 ether);
        vm.prank(supporter);
        factory.supportProject{value: 1 ether}(1, "ipfs://QmPoster");

        // Tarik dana
        uint256 beforeBalance = creator.balance;
        vm.prank(creator);
        factory.withdrawFunds(1);
        uint256 afterBalance = creator.balance;

        assertGt(afterBalance, beforeBalance); // saldo kreator naik
    }
}
