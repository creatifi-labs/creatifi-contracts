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
        (string memory name, uint256 amt, bool released, bool completed, uint8 status, , , , , , ) 
            = factory.getMilestone(1, 0);
        assertEq(name, "Pra-Produksi");
        assertEq(amt, 1 ether);
        assertEq(released, false);
        assertEq(completed, false);
        assertEq(status, uint8(ProjectFactory.MilestoneStatus.Pending));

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
        uint256 valueToSend = 3.075 ether;
        
        vm.startPrank(supporter);
        factory.supportProject{value: valueToSend}(1);
        vm.stopPrank();

        (, , , uint256 totalRaised, ) = factory.getProject(1);
        assertApproxEqAbs(totalRaised, 3 ether, 0.01 ether);
        assertEq(rewardNFT.balanceOf(supporter), 1);
        assertGt(owner.balance, 0);
    }

    function testMilestoneReleaseAndCompletionFlow() public {
        string[3] memory names = ["Pra", "Produksi", "Pasca"];
        uint256[3] memory amounts = [uint256(1 ether), uint256(2 ether), uint256(3 ether)];
        string memory rewardURI = "ipfs://Qm123";

        vm.prank(creator);
        factory.createProject("Film", 6 ether, names, amounts, rewardURI);

        vm.deal(supporter, 10 ether);
        vm.prank(supporter);
        factory.supportProject{value: 6.15 ether}(1);

        // milestone 0: release -> propose -> vote -> complete
        uint256 beforeBalance = creator.balance;
        vm.prank(creator);
        factory.releaseMilestone(1, 0);
        assertEq(creator.balance - beforeBalance, 1 ether);

        vm.prank(creator);
        factory.proposeMilestoneCompletion(1, 0, "ipfs://proof0");
        vm.prank(supporter);
        factory.voteMilestoneCompletion(1, 0, true);

        // milestone 1
        beforeBalance = creator.balance;
        vm.prank(creator);
        factory.releaseMilestone(1, 1);
        assertEq(creator.balance - beforeBalance, 2 ether);

        vm.prank(creator);
        factory.proposeMilestoneCompletion(1, 1, "ipfs://proof1");
        vm.prank(supporter);
        factory.voteMilestoneCompletion(1, 1, true);

        // milestone 2
        beforeBalance = creator.balance;
        vm.prank(creator);
        factory.releaseMilestone(1, 2);
        assertEq(creator.balance - beforeBalance, 3 ether);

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
        uint256 beforeBalance = supporter.balance;

        vm.prank(supporter);
        factory.supportProject{value: 7 ether}(1);

        (, , , uint256 totalRaised, ) = factory.getProject(1);
        assertEq(totalRaised, 5 ether);

        uint256 spent = beforeBalance - supporter.balance;
        assertApproxEqAbs(spent, 5.1707 ether, 0.01 ether);
        assertEq(rewardNFT.balanceOf(supporter), 1);
        assertApproxEqAbs(owner.balance, 0.1707 ether, 0.01 ether);
    }

    // ------------------------------------------------
    // Test voting approval (happy path)
    // ------------------------------------------------
    function testMilestoneVotingApproval() public {
        string[3] memory names = ["A", "B", "C"];
        uint256[3] memory amounts = [uint256(1 ether), uint256(1 ether), uint256(1 ether)];
        string memory rewardURI = "ipfs://QmVote";

        vm.prank(creator);
        factory.createProject("Film Vote", 3 ether, names, amounts, rewardURI);

        address supporter2 = address(0x4);
        vm.deal(supporter, 3 ether);
        vm.deal(supporter2, 3 ether);

        // FIXED: Kirim 3.075 ether agar net amount = 3 ether
        vm.prank(supporter);
        factory.supportProject{value: 1.55 ether}(1);
        vm.prank(supporter2);
        factory.supportProject{value: 1.55 ether}(1);

        vm.prank(creator);
        factory.releaseMilestone(1, 0);
        vm.prank(creator);
        factory.proposeMilestoneCompletion(1, 0, "ipfs://proof");

        // Both vote agree -> auto complete
        vm.prank(supporter);
        factory.voteMilestoneCompletion(1, 0, true);

        (, , , bool completed, uint8 status, , uint256 agreeCount, uint256 disagreeCount, , , ) 
            = factory.getMilestone(1, 0);

        assertEq(status, uint8(ProjectFactory.MilestoneStatus.Completed));
        assertEq(completed, true);
        assertEq(agreeCount, 1);
        assertEq(disagreeCount, 0);
    }

// ------------------------------------------------
// Test voting rejection -> milestone reset
// ------------------------------------------------
function testMilestoneVotingRejection() public {
    string[3] memory names = ["A", "B", "C"];
    uint256[3] memory amounts = [uint256(1 ether), uint256(1 ether), uint256(1 ether)];
    string memory rewardURI = "ipfs://QmReject";

    vm.prank(creator);
    factory.createProject("Film Reject", 3 ether, names, amounts, rewardURI);

    address supporter2 = address(0x4);
    vm.deal(supporter, 3 ether);
    vm.deal(supporter2, 3 ether);

    // FIXED
    vm.prank(supporter);
    factory.supportProject{value: 1.55 ether}(1);
    vm.prank(supporter2);
    factory.supportProject{value: 1.55 ether}(1);

    vm.prank(creator);
    factory.releaseMilestone(1, 0);
    vm.prank(creator);
    factory.proposeMilestoneCompletion(1, 0, "ipfs://badproof");

    // Both vote disagree -> milestone reset
    vm.prank(supporter);
    factory.voteMilestoneCompletion(1, 0, false);
    vm.prank(supporter2);
    factory.voteMilestoneCompletion(1, 0, false);

    (, , , bool completed, uint8 status, string memory proofURI, uint256 agreeCount, uint256 disagreeCount, uint256 totalVotes, , ) 
        = factory.getMilestone(1, 0);

    assertEq(status, uint8(ProjectFactory.MilestoneStatus.Pending));
    assertEq(completed, false);
    assertEq(keccak256(bytes(proofURI)), keccak256(bytes("")));
    assertEq(agreeCount, 0);
    assertEq(disagreeCount, 0);
    assertEq(totalVotes, 0);
}

    // ------------------------------------------------
    // Test re-proposal after rejection
    // ------------------------------------------------
    function testReproposeAfterRejection() public {
        string[3] memory names = ["A", "B", "C"];
        uint256[3] memory amounts = [uint256(1 ether), uint256(1 ether), uint256(1 ether)];
        string memory rewardURI = "ipfs://QmRepropose";

        vm.prank(creator);
        factory.createProject("Film Repropose", 3 ether, names, amounts, rewardURI);

        address supporter2 = address(0x4);
        vm.deal(supporter, 3 ether);
        vm.deal(supporter2, 3 ether);

        // FIXED
        vm.prank(supporter);
        factory.supportProject{value: 1.55 ether}(1);
        vm.prank(supporter2);
        factory.supportProject{value: 1.55 ether}(1);

        vm.prank(creator);
        factory.releaseMilestone(1, 0);

        // First proposal rejected
        vm.prank(creator);
        factory.proposeMilestoneCompletion(1, 0, "ipfs://badproof");
        vm.prank(supporter);
        factory.voteMilestoneCompletion(1, 0, false);
        vm.prank(supporter2);
        factory.voteMilestoneCompletion(1, 0, false);

        // Creator can re-propose with better proof
        vm.prank(creator);
        factory.proposeMilestoneCompletion(1, 0, "ipfs://goodproof");

        (, , , , uint8 status, string memory proofURI, , , , , ) = factory.getMilestone(1, 0);
        assertEq(status, uint8(ProjectFactory.MilestoneStatus.Proposed));
        assertEq(proofURI, "ipfs://goodproof");

        // Supporters can vote on new proposal (hasVoted reset after rejection)
        vm.prank(supporter);
        factory.voteMilestoneCompletion(1, 0, true);

        (, , , bool completed, , , , , , , ) = factory.getMilestone(1, 0);
        assertEq(completed, true);
    }

    function testCannotVoteTwice() public {
        string[3] memory names = ["A", "B", "C"];
        uint256[3] memory amounts = [uint256(1 ether), uint256(1 ether), uint256(1 ether)];
        string memory rewardURI = "ipfs://QmDouble";

        vm.prank(creator);
        factory.createProject("Film", 3 ether, names, amounts, rewardURI);

        vm.deal(supporter, 5 ether);
        
        // Kirim 3.075 ether agar net = 3 ether
        vm.prank(supporter);
        factory.supportProject{value: 3.075 ether}(1);

        vm.prank(creator);
        factory.releaseMilestone(1, 0);
        vm.prank(creator);
        factory.proposeMilestoneCompletion(1, 0, "ipfs://proof");

        vm.prank(supporter);
        factory.voteMilestoneCompletion(1, 0, true);

        vm.expectRevert("Not in voting phase");
        vm.prank(supporter);
        factory.voteMilestoneCompletion(1, 0, false);
    }

    // ================================================
    // VOTING TIMER TESTS (NEW)
    // ================================================

    // ------------------------------------------------
    // Test: Cannot finalize before deadline
    // ------------------------------------------------
    function testCannotFinalizeBeforeDeadline() public {
        string[3] memory names = ["A", "B", "C"];
        uint256[3] memory amounts = [uint256(2 ether), uint256(2 ether), uint256(2 ether)];
        string memory rewardURI = "ipfs://QmTimer";

        vm.prank(creator);
        factory.createProject("Film Timer", 6 ether, names, amounts, rewardURI);

        address supporter2 = address(0x4);
        address supporter3 = address(0x5);
        vm.deal(supporter, 5 ether);
        vm.deal(supporter2, 5 ether);
        vm.deal(supporter3, 5 ether);

        vm.prank(supporter);
        factory.supportProject{value: 2.05 ether}(1);
        vm.prank(supporter2);
        factory.supportProject{value: 2.05 ether}(1);
        vm.prank(supporter3);
        factory.supportProject{value: 2.05 ether}(1);

        vm.prank(creator);
        factory.releaseMilestone(1, 0);
        vm.prank(creator);
        factory.proposeMilestoneCompletion(1, 0, "ipfs://proof");

        // Only 1 vote (not majority yet)
        vm.prank(supporter);
        factory.voteMilestoneCompletion(1, 0, true);

        // Try to finalize before deadline (should revert)
        vm.expectRevert("Voting still active");
        factory.finalizeMilestoneVote(1, 0);
    }

    // ------------------------------------------------
    // Test: 1 dari 3 vote approve, 2 abstain -> APPROVED (100% dari yang vote)
    // ------------------------------------------------
    function testFinalizeWithOneApproveAndTwoAbstain() public {
        string[3] memory names = ["A", "B", "C"];
        uint256[3] memory amounts = [uint256(2 ether), uint256(2 ether), uint256(2 ether)];
        string memory rewardURI = "ipfs://QmAbstain";

        vm.prank(creator);
        factory.createProject("Film Abstain", 6 ether, names, amounts, rewardURI);

        address supporter2 = address(0x4);
        address supporter3 = address(0x5);
        
        vm.deal(supporter, 3 ether);
        vm.deal(supporter2, 3 ether);
        vm.deal(supporter3, 3 ether);

        vm.prank(supporter);
        factory.supportProject{value: 2.05 ether}(1);
        vm.prank(supporter2);
        factory.supportProject{value: 2.05 ether}(1);
        vm.prank(supporter3);
        factory.supportProject{value: 2.05 ether}(1);

        vm.prank(creator);
        factory.releaseMilestone(1, 0);
        vm.prank(creator);
        factory.proposeMilestoneCompletion(1, 0, "ipfs://proof");

        // Only 1 out of 3 votes approve
        // 2 others abstain (don't vote)
        vm.prank(supporter);
        factory.voteMilestoneCompletion(1, 0, true);

        // Milestone masih Proposed karena belum auto-finalize
        (, , , , uint8 statusBefore, , , , , , ) 
            = factory.getMilestone(1, 0);
        assertEq(statusBefore, uint8(ProjectFactory.MilestoneStatus.Proposed));

        // Fast forward past deadline
        vm.warp(block.timestamp + 5 days + 1);

        // Finalize -> 1 agree, 0 disagree -> agreeCount > disagreeCount -> APPROVED!
        factory.finalizeMilestoneVote(1, 0);

        (, , , bool completed, uint8 status, , uint256 agreeCount, uint256 disagreeCount, , , bool finalized) 
            = factory.getMilestone(1, 0);

        assertEq(status, uint8(ProjectFactory.MilestoneStatus.Completed));
        assertEq(completed, true);
        assertEq(agreeCount, 1);
        assertEq(disagreeCount, 0);
        assertEq(finalized, true);
    }

    // ------------------------------------------------
    // Test: Finalize with rejection after deadline
    // ------------------------------------------------
    function testFinalizeWithRejectionAfterDeadline() public {
        string[3] memory names = ["A", "B", "C"];
        uint256[3] memory amounts = [uint256(2 ether), uint256(2 ether), uint256(2 ether)];
        string memory rewardURI = "ipfs://QmReject";

        vm.prank(creator);
        factory.createProject("Film Reject Timer", 6 ether, names, amounts, rewardURI);

        address supporter2 = address(0x4);
        address supporter3 = address(0x5);
        vm.deal(supporter, 5 ether);
        vm.deal(supporter2, 5 ether);
        vm.deal(supporter3, 5 ether);

        vm.prank(supporter);
        factory.supportProject{value: 2.05 ether}(1);
        vm.prank(supporter2);
        factory.supportProject{value: 2.05 ether}(1);
        vm.prank(supporter3);
        factory.supportProject{value: 2.05 ether}(1);

        vm.prank(creator);
        factory.releaseMilestone(1, 0);
        vm.prank(creator);
        factory.proposeMilestoneCompletion(1, 0, "ipfs://badproof");

        vm.prank(supporter);
        factory.voteMilestoneCompletion(1, 0, false);

        // Fast forward past deadline
        vm.warp(block.timestamp + 5 days + 1);

        // Finalize -> should reset milestone
        factory.finalizeMilestoneVote(1, 0);

        (, , , bool completed, uint8 status, string memory proofURI, uint256 agreeCount, uint256 disagreeCount, uint256 totalVotes, , bool finalized) 
            = factory.getMilestone(1, 0);

        assertEq(status, uint8(ProjectFactory.MilestoneStatus.Pending));
        assertEq(completed, false);
        assertEq(keccak256(bytes(proofURI)), keccak256(bytes("")));
        assertEq(agreeCount, 0);
        assertEq(disagreeCount, 0);
        assertEq(totalVotes, 0);
        assertEq(finalized, false); // reset makes finalized false again
    }

    // ------------------------------------------------
    // Test: Finalize with no votes -> reset
    // ------------------------------------------------
    function testFinalizeWithNoVotes() public {
        string[3] memory names = ["A", "B", "C"];
        uint256[3] memory amounts = [uint256(2 ether), uint256(2 ether), uint256(2 ether)];
        string memory rewardURI = "ipfs://QmNoVote";

        vm.prank(creator);
        factory.createProject("Film No Vote", 6 ether, names, amounts, rewardURI);

        address supporter2 = address(0x4);
        vm.deal(supporter, 5 ether);
        vm.deal(supporter2, 5 ether);

        vm.prank(supporter);
        factory.supportProject{value: 3.075 ether}(1);
        vm.prank(supporter2);
        factory.supportProject{value: 3.075 ether}(1);

        vm.prank(creator);
        factory.releaseMilestone(1, 0);
        vm.prank(creator);
        factory.proposeMilestoneCompletion(1, 0, "ipfs://proof");

        // No one votes
        // Fast forward past deadline
        vm.warp(block.timestamp + 5 days + 1);

        // Finalize -> should reset due to no votes
        factory.finalizeMilestoneVote(1, 0);

        (, , , bool completed, uint8 status, , , , uint256 totalVotes, , ) 
            = factory.getMilestone(1, 0);

        assertEq(status, uint8(ProjectFactory.MilestoneStatus.Pending));
        assertEq(completed, false);
        assertEq(totalVotes, 0);
    }

    // ------------------------------------------------
    // Test: Cannot finalize twice
    // ------------------------------------------------
        function testCannotFinalizeTwice() public {
        string[3] memory names = ["A", "B", "C"];
        uint256[3] memory amounts = [uint256(3 ether), uint256(3 ether), uint256(3 ether)];
        string memory rewardURI = "ipfs://QmDouble";

        vm.prank(creator);
        factory.createProject("Film Double", 9 ether, names, amounts, rewardURI);

        address supporter2 = address(0x4);
        address supporter3 = address(0x5);
        vm.deal(supporter, 5 ether);
        vm.deal(supporter2, 5 ether);
        vm.deal(supporter3, 5 ether);

        vm.prank(supporter);
        factory.supportProject{value: 3.075 ether}(1);
        vm.prank(supporter2);
        factory.supportProject{value: 3.075 ether}(1);
        vm.prank(supporter3);
        factory.supportProject{value: 3.075 ether}(1);

        vm.prank(creator);
        factory.releaseMilestone(1, 0);
        vm.prank(creator);
        factory.proposeMilestoneCompletion(1, 0, "ipfs://proof");

        vm.prank(supporter);
        factory.voteMilestoneCompletion(1, 0, true);


        // Fast forward
        vm.warp(block.timestamp + 5 days + 1);

        // First finalize
        factory.finalizeMilestoneVote(1, 0);

        // Try to finalize again (should revert)
        vm.expectRevert("Not in voting phase");
        factory.finalizeMilestoneVote(1, 0);
    }

    // ------------------------------------------------
    // Test: Voting deadline is set correctly
    // ------------------------------------------------
    function testVotingDeadlineIsSet() public {
        string[3] memory names = ["A", "B", "C"];
        uint256[3] memory amounts = [uint256(2 ether), uint256(2 ether), uint256(2 ether)];
        string memory rewardURI = "ipfs://QmDeadline";

        vm.prank(creator);
        factory.createProject("Film Deadline", 6 ether, names, amounts, rewardURI);

        vm.deal(supporter, 10 ether);
        vm.prank(supporter);
        factory.supportProject{value: 6.15 ether}(1);

        vm.prank(creator);
        factory.releaseMilestone(1, 0);

        uint256 proposalTime = block.timestamp;
        vm.prank(creator);
        factory.proposeMilestoneCompletion(1, 0, "ipfs://proof");

        (, , , , , , , , , uint256 voteDeadline, ) = factory.getMilestone(1, 0);
        
        assertEq(voteDeadline, proposalTime + 5 days);
    }

    // ------------------------------------------------
    // Test: getSupportedProjects()
    // ------------------------------------------------
    function testGetSupportedProjects() public {
        string[3] memory names = ["Pra", "Produksi", "Pasca"];
        uint256[3] memory amounts = [uint256(3 ether), uint256(3 ether), uint256(3 ether)];
        string memory rewardURI = "ipfs://QmSupported";

        vm.prank(creator);
        factory.createProject("Film Supported", 9 ether, names, amounts, rewardURI);

        address supporter2 = address(0x4);
        address supporter3 = address(0x5);

        vm.deal(supporter, 8 ether);
        vm.deal(supporter2, 8 ether);
        vm.deal(supporter3, 8 ether);

        // tiga supporter mendukung proyek 1
        vm.prank(supporter);
        factory.supportProject{value: 3.075 ether}(1);
        vm.prank(supporter2);
        factory.supportProject{value: 3.075 ether}(1);
        vm.prank(supporter3);
        factory.supportProject{value: 3.075 ether}(1);

        // supporter1 dan supporter2 dukung proyek lain
        string[3] memory names2 = ["A", "B", "C"];
        uint256[3] memory amounts2 = [uint256(2 ether), uint256(2 ether), uint256(2 ether)];
        string memory rewardURI2 = "ipfs://QmAnother";

        vm.prank(creator);
        factory.createProject("Film Another", 6 ether, names2, amounts2, rewardURI2);

        vm.prank(supporter);
        factory.supportProject{value: 3.075 ether}(2);
        vm.prank(supporter2);
        factory.supportProject{value: 3.075 ether}(2);

        // cek proyek yang didukung supporter
        uint256[] memory supporter1Projects = factory.getSupportedProjects(supporter);
        uint256[] memory supporter2Projects = factory.getSupportedProjects(supporter2);
        uint256[] memory supporter3Projects = factory.getSupportedProjects(supporter3);

        assertEq(supporter1Projects.length, 2); // dukung project 1 dan 2
        assertEq(supporter2Projects.length, 2); // dukung project 1 dan 2
        assertEq(supporter3Projects.length, 1); // cuma project 1

        assertEq(supporter1Projects[0], 1);
        assertEq(supporter1Projects[1], 2);
    }

}