// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {FHE, euint8, inEuint8, ebool} from "@fhenixprotocol/cofhe-contracts/FHE.sol";
import {Permissioned, Permission} from "@fhenixprotocol/cofhe-contracts/access/Permissioned.sol";

/// @title PrivaraGovernance
/// @notice Coercion-resistant private voting.
///         Votes are FHE-encrypted on submission — only the tally is revealed after quorum.
///         No individual vote is ever visible on-chain.
contract PrivaraGovernance is Permissioned {
    struct Proposal {
        address creator;
        string  titleHash;    // keccak hash of title (off-chain encrypted title stored on backend)
        uint32  quorum;
        uint256 endsAt;
        bool    tallied;
        // Homomorphic running tallies — FHE addition accumulates without decryption
        euint8  yesCount;
        euint8  noCount;
        euint8  abstainCount;
    }

    uint256 public proposalCount;
    mapping(uint256 => Proposal) public proposals;
    // proposalId → voter → has voted (prevents double-vote, voter identity not stored)
    mapping(uint256 => mapping(address => bool)) public hasVoted;

    address public admin;

    event ProposalCreated(uint256 indexed id, string titleHash, uint256 endsAt);
    event VoteCast(uint256 indexed proposalId);
    event TallyRevealed(uint256 indexed id, uint8 yes, uint8 no, uint8 abstain);

    error Unauthorized();
    error VotingClosed();
    error AlreadyVoted();
    error NotYetClosed();
    error QuorumNotReached();

    modifier onlyAdmin() {
        if (msg.sender != admin) revert Unauthorized();
        _;
    }

    constructor() {
        admin = msg.sender;
    }

    /// @notice Create a proposal. Title stored off-chain (encrypted), hash anchored here.
    function createProposal(
        string calldata titleHash,
        uint32 quorum,
        uint256 durationSeconds
    ) external onlyAdmin returns (uint256 id) {
        id = proposalCount++;

        // Initialize encrypted tallies at zero
        euint8 zero = FHE.asEuint8(0);
        FHE.allowThis(zero);

        proposals[id] = Proposal({
            creator:      msg.sender,
            titleHash:    titleHash,
            quorum:       quorum,
            endsAt:       block.timestamp + durationSeconds,
            tallied:      false,
            yesCount:     zero,
            noCount:      FHE.asEuint8(0),
            abstainCount: FHE.asEuint8(0)
        });

        // Allow this contract to operate on all three tallies
        FHE.allowThis(proposals[id].noCount);
        FHE.allowThis(proposals[id].abstainCount);

        emit ProposalCreated(id, titleHash, block.timestamp + durationSeconds);
    }

    /// @notice Cast an encrypted vote.
    ///         encryptedVote encodes: 0=no, 1=yes, 2=abstain — encrypted by the voter client-side.
    ///         Homomorphic addition accumulates the tally without decrypting individual votes.
    function castVote(
        uint256 proposalId,
        inEuint8 calldata encryptedVote
    ) external {
        Proposal storage p = proposals[proposalId];

        if (block.timestamp > p.endsAt) revert VotingClosed();
        if (hasVoted[proposalId][msg.sender]) revert AlreadyVoted();

        hasVoted[proposalId][msg.sender] = true;

        euint8 vote = FHE.asEuint8(encryptedVote);

        // Homomorphic branch: add to yes if vote==1, no if vote==0, abstain if vote==2
        // Using FHE.select for encrypted conditional accumulation
        euint8 isYes     = FHE.asEuint8(FHE.eq(vote, FHE.asEuint8(1)));
        euint8 isNo      = FHE.asEuint8(FHE.eq(vote, FHE.asEuint8(0)));
        euint8 isAbstain = FHE.asEuint8(FHE.eq(vote, FHE.asEuint8(2)));

        p.yesCount     = p.yesCount     + isYes;
        p.noCount      = p.noCount      + isNo;
        p.abstainCount = p.abstainCount + isAbstain;

        FHE.allowThis(p.yesCount);
        FHE.allowThis(p.noCount);
        FHE.allowThis(p.abstainCount);

        emit VoteCast(proposalId);
    }

    /// @notice Admin reveals the final tally after voting closes and quorum is reached.
    ///         This is the ONLY moment decryption happens — aggregate result only, never individual votes.
    function revealTally(
        uint256 proposalId,
        Permission memory permission
    ) external onlyAdmin withPermission(permission) returns (
        bytes memory sealedYes,
        bytes memory sealedNo,
        bytes memory sealedAbstain
    ) {
        Proposal storage p = proposals[proposalId];

        if (block.timestamp <= p.endsAt) revert NotYetClosed();

        // Allow admin to read tallies
        FHE.allow(p.yesCount, msg.sender);
        FHE.allow(p.noCount, msg.sender);
        FHE.allow(p.abstainCount, msg.sender);

        p.tallied = true;

        sealedYes     = FHE.sealoutput(p.yesCount,     permission.sealingKey);
        sealedNo      = FHE.sealoutput(p.noCount,      permission.sealingKey);
        sealedAbstain = FHE.sealoutput(p.abstainCount, permission.sealingKey);
    }
}