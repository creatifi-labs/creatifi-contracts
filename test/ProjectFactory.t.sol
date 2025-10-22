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
        string memory rewardURI = "ipfs://QmStandardBadge";

        vm.startPrank(creator);
        factory.createProject("Film Rara", 5 ether, names, amounts, rewardURI);
        vm.stopPrank();

        (address c, string memory title, uint256 target, , bool done) = factory.getProject(1);
        assertEq(c, creator);
        assertEq(title, "Film Rara");
        assertEq(target, 5 ether);
        assertEq(done, false);

        // pastikan milestone pertama tersimpan dengan benar
        (string memory name, uint256 amt, bool released, bool completed, , , , ) = factory.getMilestone(1, 0);
        assertEq(name, "Pra-Produksi");
        assertEq(amt, 1 ether);
        assertEq(released, false);
        assertEq(completed, false);

        // rewardURI juga tersimpan
        string memory uri = factory.getProjectRewardURI(1);
        assertEq(uri, rewardURI);
    }

    function testSupportProjectAndMintNFT() public {
        string[3] memory names = ["A", "B", "C"];
        uint256[3] memory amounts = [uint256(1 ether), uint256(1 ether), uint256(1 ether)];
        string memory rewardURI = "ipfs://QmPoster";

        vm.prank(creator);
        factory.createProject("Film Indie", 3 ether, names, amounts, rewardURI);

        vm.deal(supporter, 5 ether);
        
        // Untuk mencapai 3 ether di proyek, supporter harus kirim lebih
        // Formula: netAmount = msg.value - (msg.value * 25 / 1025)
        // Untuk netAmount = 3 ether, msg.value ≈ 3.075 ether
        uint256 valueToSend = 3.075 ether;
        
        vm.startPrank(supporter);
        factory.supportProject{value: valueToSend}(1);
        vm.stopPrank();

        (, , , uint256 totalRaised, ) = factory.getProject(1);
        assertApproxEqAbs(totalRaised, 3 ether, 0.01 ether);
        assertEq(rewardNFT.balanceOf(supporter), 1);
        
        // Cek fee diterima owner
        assertGt(owner.balance, 0);
    }

    function testMilestoneReleaseAndCompletionFlow() public {
        string[3] memory names = ["Pra", "Produksi", "Pasca"];
        uint256[3] memory amounts = [uint256(1 ether), uint256(2 ether), uint256(3 ether)];
        string memory rewardURI = "ipfs://Qm123";

        vm.prank(creator);
        factory.createProject("Film", 6 ether, names, amounts, rewardURI);

        // supporter biayai penuh (6 ether + fee 2.5%)
        // Untuk 6 ether net, perlu kirim 6.15 ether
        vm.deal(supporter, 10 ether);
        vm.prank(supporter);
        factory.supportProject{value: 6.15 ether}(1);

        // milestone 0 bisa dicairkan
        uint256 beforeBalance = creator.balance;
        vm.prank(creator);
        factory.releaseMilestone(1, 0);
        uint256 afterBalance = creator.balance;
        assertEq(afterBalance - beforeBalance, 1 ether);

        // now simulate completion via proposal + voting (since markMilestoneComplete removed)
        vm.prank(creator);
        factory.proposeMilestoneCompletion(1, 0, "ipfs://proof0");

        vm.prank(supporter);
        factory.voteMilestoneCompletion(1, 0, true);

        // milestone 1 can be released after previous completed by vote
        beforeBalance = creator.balance;
        vm.prank(creator);
        factory.releaseMilestone(1, 1);
        afterBalance = creator.balance;
        assertEq(afterBalance - beforeBalance, 2 ether);

        // propose + vote milestone 1 completion
        vm.prank(creator);
        factory.proposeMilestoneCompletion(1, 1, "ipfs://proof1");
        vm.prank(supporter);
        factory.voteMilestoneCompletion(1, 1, true);

        // release final milestone
        beforeBalance = creator.balance;
        vm.prank(creator);
        factory.releaseMilestone(1, 2);
        afterBalance = creator.balance;
        assertEq(afterBalance - beforeBalance, 3 ether);

        // setelah release terakhir, project dianggap selesai
        (, , , , bool allReleased) = factory.getProject(1);
        assertEq(allReleased, true);
    }

    function testCannotReleaseOutOfOrder() public {
        string[3] memory names = ["M1", "M2", "M3"];
        uint256[3] memory amts = [uint256(1 ether), uint256(1 ether), uint256(1 ether)];
        string memory rewardURI = "ipfs://QmXX";

        vm.prank(creator);
        factory.createProject("FilmX", 3 ether, names, amts, rewardURI);

        vm.deal(supporter, 5 ether);
        vm.prank(supporter);
        factory.supportProject{value: 3.075 ether}(1);

        // harus gagal karena milestone 0 belum complete
        vm.expectRevert("Previous milestone not done");
        vm.prank(creator);
        factory.releaseMilestone(1, 1);
    }

    function testSupportRefundExcessDonation() public {
        string[3] memory names = ["Pra", "Produksi", "Pasca"];
        uint256[3] memory amounts = [uint256(1 ether), uint256(2 ether), uint256(2 ether)];
        string memory rewardURI = "ipfs://QmBadgeRara";

        vm.prank(creator);
        factory.createProject("Film Rara", 5 ether, names, amounts, rewardURI);

        vm.deal(supporter, 10 ether);
        vm.startPrank(supporter);

        uint256 beforeBalance = supporter.balance;

        // Support dengan 7 ETH 
        // Fee akan diambil dulu: 7 * 25/1025 ≈ 0.1707 ETH
        // Net amount: 7 - 0.1707 ≈ 6.829 ETH
        // Target hanya 5 ETH, jadi excess ≈ 1.829 ETH akan di-refund
        factory.supportProject{value: 7 ether}(1);

        uint256 afterBalance = supporter.balance;
        vm.stopPrank();

        (, , , uint256 totalRaised, ) = factory.getProject(1);
        assertEq(totalRaised, 5 ether);

        // Hitung berapa yang sebenarnya spent
        // Fee: 7 * 25/1025 ≈ 0.1707 ETH
        // Accepted: 5 ETH
        // Total spent: 5 + 0.1707 ≈ 5.1707 ETH
        uint256 spent = beforeBalance - afterBalance;
        assertApproxEqAbs(spent, 5.1707 ether, 0.01 ether);

        // NFT tetap di-mint
        assertEq(rewardNFT.balanceOf(supporter), 1);
        
        // Owner menerima fee
        assertApproxEqAbs(owner.balance, 0.1707 ether, 0.01 ether);
    }

    // Test fee calculation
    function testFeeCalculation() public {
        string[3] memory names = ["A", "B", "C"];
        uint256[3] memory amounts = [uint256(1 ether), uint256(1 ether), uint256(1 ether)];
        string memory rewardURI = "ipfs://QmTest";

        vm.prank(creator);
        factory.createProject("Test Project", 3 ether, names, amounts, rewardURI);

        vm.deal(supporter, 10 ether);
        
        uint256 ownerBalanceBefore = owner.balance;
        
        vm.prank(supporter);
        factory.supportProject{value: 1 ether}(1);
        
        uint256 ownerBalanceAfter = owner.balance;
        uint256 feeReceived = ownerBalanceAfter - ownerBalanceBefore;
        
        // Fee harus ≈ 1 ether * 25/1025 ≈ 0.024390 ether
        assertApproxEqAbs(feeReceived, 0.024390 ether, 0.0001 ether);
    }

    // Test multiple supporters
    function testMultipleSupporters() public {
        string[3] memory names = ["A", "B", "C"];
        uint256[3] memory amounts = [uint256(1 ether), uint256(1 ether), uint256(1 ether)];
        string memory rewardURI = "ipfs://QmMulti";

        vm.prank(creator);
        factory.createProject("Multi Support", 3 ether, names, amounts, rewardURI);

        address supporter2 = address(0x4);
        
        vm.deal(supporter, 5 ether);
        vm.deal(supporter2, 5 ether);
        
        // Supporter 1: kirim 1.5 ether
        vm.prank(supporter);
        factory.supportProject{value: 1.5 ether}(1);
        
        // Supporter 2: kirim 1.5 ether
        vm.prank(supporter2);
        factory.supportProject{value: 1.5 ether}(1);
        
        // Cek total raised mendekati 3 ether
        (, , , uint256 totalRaised, ) = factory.getProject(1);
        assertApproxEqAbs(totalRaised, 3 ether, 0.1 ether);
        
        // Kedua supporter dapat NFT
        assertEq(rewardNFT.balanceOf(supporter), 1);
        assertEq(rewardNFT.balanceOf(supporter2), 1);
    }

    // Test cannot release before target reached
    function testCannotReleaseBeforeTargetReached() public {
        string[3] memory names = ["A", "B", "C"];
        uint256[3] memory amounts = [uint256(1 ether), uint256(1 ether), uint256(1 ether)];
        string memory rewardURI = "ipfs://QmTest";

        vm.prank(creator);
        factory.createProject("Test", 3 ether, names, amounts, rewardURI);

        // Support hanya sebagian
        vm.deal(supporter, 5 ether);
        vm.prank(supporter);
        factory.supportProject{value: 1 ether}(1);

        // Coba release milestone harus gagal
        vm.expectRevert("Target not reached");
        vm.prank(creator);
        factory.releaseMilestone(1, 0);
    }

    // Test only creator can release milestone
    function testOnlyCreatorCanReleaseMilestone() public {
        string[3] memory names = ["A", "B", "C"];
        uint256[3] memory amounts = [uint256(1 ether), uint256(1 ether), uint256(1 ether)];
        string memory rewardURI = "ipfs://QmTest";

        vm.prank(creator);
        factory.createProject("Test", 3 ether, names, amounts, rewardURI);

        vm.deal(supporter, 5 ether);
        vm.prank(supporter);
        factory.supportProject{value: 3.075 ether}(1);

        // Non-creator coba release harus gagal
        vm.expectRevert("Only creator");
        vm.prank(supporter);
        factory.releaseMilestone(1, 0);
    }

    // ------------------------------------------------
    // ✅ TEST: Voting milestone oleh supporter
    // ------------------------------------------------
    function testMilestoneVotingFlow() public {
        // 1) Buat proyek
        string[3] memory names = ["Pra", "Produksi", "Pasca"];
        uint256[3] memory amounts = [uint256(1 ether), uint256(1 ether), uint256(1 ether)];
        string memory rewardURI = "ipfs://QmVoteProof";

        vm.prank(creator);
        factory.createProject("Film Voting", 3 ether, names, amounts, rewardURI);

        // 2) Dua supporter biayai proyek sampai penuh
        address supporter2 = address(0x4);
        vm.deal(supporter, 3 ether);
        vm.deal(supporter2, 3 ether);

        vm.prank(supporter);
        factory.supportProject{value: 1.5 ether}(1);
        vm.prank(supporter2);
        factory.supportProject{value: 1.5 ether}(1);

        // 3) Creator release milestone 0
        vm.prank(creator);
        factory.releaseMilestone(1, 0);

        // 4) Creator ajukan proposal selesai milestone 0
        vm.prank(creator);
        factory.proposeMilestoneCompletion(1, 0, "ipfs://QmProof0");

        // 5) Cek status milestone berubah ke Proposed
        (, , , , uint8 statusBefore, , , ) = factory.getMilestone(1, 0);
        assertEq(uint8(statusBefore), uint8(ProjectFactory.MilestoneStatus.Proposed));

        // 6) Supporter 1 vote setuju
        vm.prank(supporter);
        factory.voteMilestoneCompletion(1, 0, true);

        // 7) Supporter 2 juga vote setuju
        vm.prank(supporter2);
        factory.voteMilestoneCompletion(1, 0, true);

        // 8) Setelah >50% setuju, milestone otomatis completed
        (, , , bool completed, uint8 statusAfter, string memory proofURI, uint256 agreeCount, uint256 totalVotes)
            = factory.getMilestone(1, 0);

        assertEq(statusAfter, uint8(ProjectFactory.MilestoneStatus.Completed));
        assertEq(completed, true);
        assertEq(agreeCount, 2);
        assertEq(totalVotes, 2);
        assertEq(proofURI, "ipfs://QmProof0");
    }

    // ------------------------------------------------
    // ❌ TEST: Supporter tidak bisa vote dua kali
    // ------------------------------------------------
    function testCannotVoteTwice() public {
        string[3] memory names = ["Pra", "Produksi", "Pasca"];
        uint256[3] memory amounts = [uint256(1 ether), uint256(1 ether), uint256(1 ether)];
        string memory rewardURI = "ipfs://QmDoubleVote";

        vm.prank(creator);
        factory.createProject("Film DoubleVote", 3 ether, names, amounts, rewardURI);

        vm.deal(supporter, 3 ether);
        vm.prank(supporter);
        factory.supportProject{value: 3 ether}(1);

        vm.prank(creator);
        factory.releaseMilestone(1, 0);
        vm.prank(creator);
        factory.proposeMilestoneCompletion(1, 0, "ipfs://QmProof");

        // supporter vote sekali
        vm.prank(supporter);
        factory.voteMilestoneCompletion(1, 0, true);

        // vote lagi harus gagal
        vm.expectRevert("Already voted");
        vm.prank(supporter);
        factory.voteMilestoneCompletion(1, 0, false);
    }
}
