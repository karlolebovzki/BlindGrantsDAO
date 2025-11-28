// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/**
 * Blind Grants DAO (Zama FHEVM)
 *
 * Spec:
 * - Applicants submit proposals with ENCRYPTED request amount (uint64) and ENCRYPTED score/metric (uint16).
 * - DAO policy (minScore, maxAsk) is stored ENCRYPTED by the owner.
 * - On evaluation, the contract computes an ENCRYPTED verdict:
 *       approved = (score >= minScore) && (ask <= maxAsk)
 *   and marks the verdict as PUBLICLY DECRYPTABLE, so anyone can reveal the result (publicDecrypt).
 * - Amounts and metrics remain hidden (only handles are visible).
 *
 * Notes:
 * - Uses ONLY official Zama FHE Solidity library + SepoliaConfig.
 * - No FHE ops in view/pure funcs.
 * - euint256 arithmetic is avoided; we use euint64/euint16 for ops.
 */

import {
    FHE,
    ebool,
    euint16,
    euint64,
    externalEuint16,
    externalEuint64
} from "@fhevm/solidity/lib/FHE.sol";

import { ZamaEthereumConfig } from "@fhevm/solidity/config/ZamaConfig.sol";

contract BlindGrantsDAO is ZamaEthereumConfig {
    /* ───────── Version & Ownership ───────── */

    function version() external pure returns (string memory) {
        return "BlindGrantsDAO/1.0.0";
    }

    address public owner;
    modifier onlyOwner() { require(msg.sender == owner, "Not owner"); _; }

    constructor() {
        owner = msg.sender;

        // Initialize policy to permissive defaults:
        _minScore = FHE.asEuint16(0);
        _maxAsk   = FHE.asEuint64(type(uint64).max);

        // Reuse by contract across txs
        FHE.allowThis(_minScore);
        FHE.allowThis(_maxAsk);
    }

    function transferOwnership(address newOwner) external onlyOwner {
        require(newOwner != address(0), "Zero owner");
        owner = newOwner;
    }

    /* ───────── Policy (Encrypted) ───────── */

    euint16 private _minScore; // applicant.score >= minScore
    euint64 private _maxAsk;   // applicant.ask <= maxAsk

    event PolicyUpdated(bytes32 minScoreH, bytes32 maxAskH, bool encryptedInputs);
    event PolicyMadePublic();

    /// @notice Set encrypted policy (owner).
    function setPolicyEncrypted(
        externalEuint16 minScoreExt,
        externalEuint64 maxAskExt,
        bytes calldata  proof
    ) external onlyOwner
    {
        euint16 ms = FHE.fromExternal(minScoreExt, proof);
        euint64 ma = FHE.fromExternal(maxAskExt,  proof);

        _minScore = ms;
        _maxAsk   = ma;

        FHE.allowThis(_minScore);
        FHE.allowThis(_maxAsk);

        emit PolicyUpdated(FHE.toBytes32(_minScore), FHE.toBytes32(_maxAsk), true);
    }

    /// @notice DEV ONLY: set plain policy (converted to on-chain encrypted constants).
    function setPolicyPlain(uint16 minScorePlain, uint64 maxAskPlain) external onlyOwner {
        _minScore = FHE.asEuint16(minScorePlain);
        _maxAsk   = FHE.asEuint64(maxAskPlain);

        FHE.allowThis(_minScore);
        FHE.allowThis(_maxAsk);

        emit PolicyUpdated(FHE.toBytes32(_minScore), FHE.toBytes32(_maxAsk), false);
    }

    /// @notice Optionally make current policy values publicly decryptable (audit/demo).
    function makePolicyPublic() external onlyOwner {
        FHE.makePubliclyDecryptable(_minScore);
        FHE.makePubliclyDecryptable(_maxAsk);
        emit PolicyMadePublic();
    }

    /// @notice Return ciphertext handles of the policy.
    function getPolicyHandles() external view returns (bytes32 minScoreH, bytes32 maxAskH) {
        return (FHE.toBytes32(_minScore), FHE.toBytes32(_maxAsk));
    }

    /* ───────── Proposals ───────── */

    struct Proposal {
        address applicant; // who submitted
        euint64 ask;       // encrypted requested amount
        euint16 score;     // encrypted metric score
        bool    decided;   // evaluation done
        bytes32 verdictH;  // handle of ebool verdict (publicly decryptable)
    }

    Proposal[] private _proposals;

    event ProposalSubmitted(
        uint256 indexed id,
        address indexed applicant,
        bytes32 askHandle,
        bytes32 scoreHandle
    );

    /// @notice Submit a proposal with encrypted ask & score.
    function submitProposal(
        externalEuint64 askExt,
        externalEuint16 scoreExt,
        bytes calldata  proof
    ) external returns (uint256 id)
    {
        euint64 askCt   = FHE.fromExternal(askExt,   proof);
        euint16 scoreCt = FHE.fromExternal(scoreExt, proof);

        // Allow contract to reuse values across txs
        FHE.allowThis(askCt);
        FHE.allowThis(scoreCt);

        id = _proposals.length;
        _proposals.push(Proposal({
            applicant: msg.sender,
            ask: askCt,
            score: scoreCt,
            decided: false,
            verdictH: bytes32(0)
        }));

        emit ProposalSubmitted(
            id,
            msg.sender,
            FHE.toBytes32(askCt),
            FHE.toBytes32(scoreCt)
        );
    }

    event ProposalEvaluated(
        uint256 indexed id,
        address indexed evaluator,
        bytes32 verdictHandle // ebool; publicly decryptable
    );

    /**
     * @notice Evaluate a proposal against encrypted policy.
     *         Decision logic: approved = (score >= minScore) && (ask <= maxAsk)
     *         The verdict is made PUBLICLY DECRYPTABLE (global readability).
     */
    function evaluate(uint256 id) external {
        require(id < _proposals.length, "Bad id");
        Proposal storage p = _proposals[id];
        require(!p.decided, "Already decided");

        // Comparisons on ciphertexts
        ebool okScore = FHE.ge(p.score, _minScore);
        ebool okAsk   = FHE.le(p.ask,   _maxAsk);
        ebool approved = FHE.and(okScore, okAsk);

        // Public decision: anyone may reveal via publicDecrypt
        FHE.makePubliclyDecryptable(approved);

        // (Optional) contract reuse if needed later
        FHE.allowThis(approved);

        // Store handle & mark decided
        p.verdictH = FHE.toBytes32(approved);
        p.decided = true;

        emit ProposalEvaluated(id, msg.sender, p.verdictH);
    }

    /* ───────── Views / Getters (no FHE ops) ───────── */

    function proposalsCount() external view returns (uint256) {
        return _proposals.length;
    }

    /// @notice Public metadata & ciphertext handles (no secret revealed).
    function getProposal(uint256 id)
        external
        view
        returns (
            address applicant,
            bool    decided,
            bytes32 askHandle,
            bytes32 scoreHandle,
            bytes32 verdictHandle
        )
    {
        require(id < _proposals.length, "Bad id");
        Proposal storage p = _proposals[id];
        return (
            p.applicant,
            p.decided,
            FHE.toBytes32(p.ask),
            FHE.toBytes32(p.score),
            p.verdictH
        );
    }
}
