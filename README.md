# Blind Grants DAO · Zama FHEVM

**One‑liner:** Fully homomorphic, **blind grant allocation** for DAOs — applicants submit encrypted asks & metrics; the chain publishes **only the final verdict** (Approved/Rejected). Built on Zama FHEVM with Relayer SDK **0.2.0**.

---

## Table of Contents

* [Overview](#overview)
* [Features](#features)
* [Smart Contract API](#smart-contract-api)
* [How It Works](#how-it-works)
* [Project Layout](#project-layout)
* [Install & Run](#install--run)
* [Usage](#usage)
* [Troubleshooting](#troubleshooting)
* [Security Notes](#security-notes)
* [License](#license)

---

## Overview

**Blind Grants DAO** keeps all sensitive inputs encrypted on‑chain: grant **ask** (uint64) and **metric score** (uint16). A DAO policy (encrypted `minScore` and `maxAsk`) is set by the owner. Anyone can call `evaluate(id)`; the contract computes the decision **homomorphically** and marks only the **verdict** as **publicly decryptable**. Numbers remain hidden; the community sees a transparent Yes/No outcome.

Built with the **official** Zama FHEVM Solidity library and the **Relayer SDK 0.2.0** for encryption and decryption flows.

---

## Features

* 🔐 **Encrypted inputs**: applicants’ `ask` and `score` are stored as ciphertexts (`euint64`, `euint16`).
* 🛡️ **Encrypted policy**: owner sets `minScore` & `maxAsk` privately.
* 🧮 **FHE decision**: `approved = (score ≥ minScore) && (ask ≤ maxAsk)` computed on ciphertexts.
* 🌍 **Public outcome**: verdict is marked with `FHE.makePubliclyDecryptable` → anyone can reveal via `publicDecrypt`.
* 🧰 **Admin tooling**: encrypted/plain policy setters, optional audit mode, read‑only handles for audits.
* ⚙️ **No deprecated packages**: only official Zama libs; Ethers v6 for wallet/tx/events.

---

## Smart Contract API

> Contract name used in this project: **`BlindGrantsDAO`** (deployed at the address above).

**Policy (owner)**

* `setPolicyEncrypted(bytes32 minScoreExt, bytes32 maxAskExt, bytes proof)` — set encrypted policy (Relayer SDK: `add16`, `add64`).
* `setPolicyPlain(uint16 minScore, uint64 maxAsk)` — dev‑only plain inputs (converted to ciphertext on-chain).
* `makePolicyPublic()` — mark policy values as publicly decryptable (for audits).
* `getPolicyHandles() → (bytes32, bytes32)` — read ciphertext handles.

**Proposals**

* `submitProposal(bytes32 askExt, bytes32 scoreExt, bytes proof) → uint256` — applicant submits encrypted ask/score.
* `evaluate(uint256 id)` — compute decision and make the verdict publicly decryptable.
* `proposalsCount() → uint256`
* `getProposal(uint256 id) → (address applicant, bool decided, bytes32 askH, bytes32 scoreH, bytes32 verdictH)`

**Events**

* `ProposalSubmitted(id, applicant, askHandle, scoreHandle)`
* `ProposalEvaluated(id, evaluator, verdictHandle)`

---

frontend/
  public/
    index.html    # SPA using Relayer SDK 0.2.0 + Ethers v6
contracts/
  BlindGrantsDAO.sol   # reference contract
README.md
```

---

## Usage

**Connect**

* Open the app → **Connect Wallet** → the app auto‑switches to Sepolia if needed.

**Owner: set policy (encrypted)**

* Enter `minScore` (uint16) & `maxAsk` (uint64) → **Set Encrypted**.
* Handles appear below; values stay hidden. (Plain setter is for dev only.)

**Applicant: submit proposal**

* Enter `ask` (uint64) & `score` (uint16) → **Submit Encrypted Proposal**.
* The proposal appears in the list with ciphertext handles.

**Evaluate**

* Input **Proposal ID** → **Evaluate**.
* Then click **Decrypt verdict** (or **Refresh & Decrypt**) to run **`publicDecrypt`** and display **Approved/Rejected**.

---

## Troubleshooting

* **COOP/COEP / WASM errors** → run via HTTP (not `file://`) and keep the meta tags in `<head>`.
* **Wrong network** → approve the wallet prompt to switch to Sepolia (`0xaa36a7`).
* **Public decrypt fails** → make sure the proposal is already **decided** (evaluated). The frontend supports both `publicDecrypt([{ handle, contractAddress }])` and a fallback to `publicDecrypt([handle])` depending on SDK build.
* **Policy buttons disabled** → you’re not the contract owner.

---

## Security Notes

* Only official Zama libraries; no deprecated packages.
* No FHE ops inside `view`/`pure` functions.
* Numbers are kept secret; only verdicts are public by design.
* `makePolicyPublic()` intentionally reveals policy values for audits — use with care.
* Review gas, event parsing, and rate‑limits before production.

---

## License

