// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/ProjectFactory.sol";
import "../src/RewardNFT.sol";
import "../src/ReputationManager.sol";

contract ProjectFactoryMilestoneTest is Test {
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
        factory = new ProjectFactory(address(rewardNFT), address(reputationManager), owner);

        // Set factory sebagai minter dan pengelola reputasi
        vm.prank(owner);
        rewardNFT.setMinter(address(factory), true);
        vm.prank(owner);
        reputationManager.setFactory(address(factory));
    }

    function testCreateProjectWithMilestones() public {
        string[3] memory names = ["Pra-Produksi", "Produksi", "Pasca-Produksi"];
        uint256[3] memory amounts = [uint256(1 ether), uint256(2 ether), uint256(2 ether)];

        vm.startPrank(creator);
        factory.createProject("Film Rara", 5 ether, names, amounts);
        vm.stopPrank();

        (address c, string memory title, uint256 target, , bool done) = factory.getProject(1);
        assertEq(c, creator);
        assertEq(title, "Film Rara");
        assertEq(target, 5 ether);
        assertEq(done, false);

        // pastikan milestone pertama tersimpan dengan benar
        (string memory name, uint256 amt, bool released, bool completed) = factory.getMilestone(1, 0);
        assertEq(name, "Pra-Produksi");
        assertEq(amt, 1 ether);
        assertEq(released, false);
        assertEq(completed, false);
    }

    function testSupportProjectAndMintNFT() public {
        string[3] memory names = ["A", "B", "C"];
        uint256[3] memory amounts = [uint256(1 ether), uint256(1 ether), uint256(1 ether)];

        vm.prank(creator);
        factory.createProject("Film Indie", 3 ether, names, amounts);

        vm.deal(supporter, 5 ether);
        vm.startPrank(supporter);
        factory.supportProject{value: 3 ether}(1, "ipfs://QmPoster");
        vm.stopPrank();

        (, , , uint256 totalRaised, ) = factory.getProject(1);
        assertEq(totalRaised, 3 ether);
        assertEq(rewardNFT.balanceOf(supporter), 1);
    }

    function testMilestoneReleaseAndCompletionFlow() public {
        string[3] memory names = ["Pra", "Produksi", "Pasca"];
        uint256[3] memory amounts = [uint256(1 ether), uint256(2 ether), uint256(3 ether)];

        vm.prank(creator);
        factory.createProject("Film", 6 ether, names, amounts);

        // supporter biayai penuh
        vm.deal(supporter, 10 ether);
        vm.prank(supporter);
        factory.supportProject{value: 6 ether}(1, "ipfs://Qm123");

        // milestone 0 bisa dicairkan
        uint256 beforeBalance = creator.balance;
        vm.prank(creator);
        factory.releaseMilestone(1, 0);
        uint256 afterBalance = creator.balance;
        assertGt(afterBalance, beforeBalance);

        // mark milestone 0 selesai
        vm.prank(creator);
        factory.markMilestoneComplete(1, 0);

        // milestone 1 bisa dicairkan setelah mark complete
        beforeBalance = creator.balance;
        vm.prank(creator);
        factory.releaseMilestone(1, 1);
        afterBalance = creator.balance;
        assertGt(afterBalance, beforeBalance);

        // milestone terakhir
        vm.prank(creator);
        factory.markMilestoneComplete(1, 1);
        vm.prank(creator);
        factory.releaseMilestone(1, 2);

        // setelah release terakhir, project dianggap selesai
        (, , , , bool allReleased) = factory.getProject(1);
        assertEq(allReleased, true);
    }

    function testCannotReleaseOutOfOrder() public {
        string[3] memory names = ["M1", "M2", "M3"];
        uint256[3] memory amts = [uint256(1 ether), uint256(1 ether), uint256(1 ether)];

        vm.prank(creator);
        factory.createProject("FilmX", 3 ether, names, amts);

        vm.deal(supporter, 3 ether);
        vm.prank(supporter);
        factory.supportProject{value: 3 ether}(1, "ipfs://QmXX");

        // harus gagal karena milestone 0 belum complete
        vm.expectRevert("Previous milestone not done");
        vm.prank(creator);
        factory.releaseMilestone(1, 1);
    }
        function testSupportRefundExcessDonation() public {
        // setup proyek baru
        string[3] memory names = ["Pra", "Produksi", "Pasca"];
        uint256[3] memory amounts = [uint256(1 ether), uint256(2 ether), uint256(2 ether)];

        vm.prank(creator);
        factory.createProject("Film Rara", 5 ether, names, amounts);

        // supporter punya saldo 10 ETH
        vm.deal(supporter, 10 ether);

        // mulai prank sebagai supporter
        vm.startPrank(supporter);

        // Simpan saldo sebelum donasi
        uint256 beforeBalance = supporter.balance;

        // Support dengan 7 ETH padahal target cuma 5 ETH
        factory.supportProject{value: 7 ether}(1, "ipfs://QmBadgeRara");

        // Hitung saldo setelah transaksi
        uint256 afterBalance = supporter.balance;

        vm.stopPrank();

        // Cek hasil
        (, , , uint256 totalRaised, ) = factory.getProject(1);

        // Pastikan totalRaised hanya 5 ETH (tidak lebih dari target)
        assertEq(totalRaised, 5 ether);

        // Pastikan supporter menerima refund (balance harus berkurang kurang dari 7 ETH)
        uint256 expectedSpent = 7 ether - 2 ether; // 2 ether dikembalikan
        assertApproxEqAbs(beforeBalance - afterBalance, expectedSpent, 0.01 ether);

        // NFT tetap di-mint
        assertEq(rewardNFT.balanceOf(supporter), 1);
    }

}
