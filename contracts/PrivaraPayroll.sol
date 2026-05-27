// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {FHE, euint128, inEuint128, euint8, inEuint8} from "@fhenixprotocol/cofhe-contracts/FHE.sol";
import {Permissioned, Permission} from "@fhenixprotocol/cofhe-contracts/access/Permissioned.sol";

/// @title PrivaraPayroll
/// @notice On-chain encrypted payroll ledger using FHE.
///         Amounts are stored as euint128 — never visible on-chain.
///         Only the payee can decrypt their own payout via a sealed permit.
contract PrivaraPayroll is Permissioned {
    struct PayrollEntry {
        address creator;
        address payee;
        euint128 amountEnc;   // FHE-encrypted amount
        uint8    currency;    // 0=USDC 1=USDT 2=ETH
        bool     processed;
        uint256  createdAt;
    }

    uint256 public entryCount;
    mapping(uint256 => PayrollEntry) public entries;
    // payee → list of their entry IDs
    mapping(address => uint256[]) public payeeEntries;
    // org admin
    address public admin;

    event EntryCreated(uint256 indexed id, address indexed payee, uint8 currency, uint256 timestamp);
    event EntryProcessed(uint256 indexed id);

    error Unauthorized();
    error AlreadyProcessed();

    modifier onlyAdmin() {
        if (msg.sender != admin) revert Unauthorized();
        _;
    }

    constructor() {
        admin = msg.sender;
    }

    /// @notice Create an encrypted payroll entry.
    ///         amount is passed as an FHE-encrypted value from the frontend via fhenix.js.
    function createEntry(
        address payee,
        inEuint128 calldata encryptedAmount,
        uint8 currency
    ) external onlyAdmin returns (uint256 id) {
        id = entryCount++;
        euint128 stored = FHE.asEuint128(encryptedAmount);

        // Grant decrypt permission only to the payee and admin
        FHE.allow(stored, payee);
        FHE.allowThis(stored);

        entries[id] = PayrollEntry({
            creator:    msg.sender,
            payee:      payee,
            amountEnc:  stored,
            currency:   currency,
            processed:  false,
            createdAt:  block.timestamp
        });

        payeeEntries[payee].push(id);
        emit EntryCreated(id, payee, currency, block.timestamp);
    }

    /// @notice Mark an entry as processed (payment sent off-chain).
    function markProcessed(uint256 id) external onlyAdmin {
        if (entries[id].processed) revert AlreadyProcessed();
        entries[id].processed = true;
        emit EntryProcessed(id);
    }

    /// @notice Payee seals (decrypts) their own payout amount using a permit.
    ///         The sealed output is only readable client-side with the permit's sealing key.
    function getSealedAmount(
        uint256 id,
        Permission memory permission
    ) external view withPermission(permission) returns (bytes memory) {
        PayrollEntry storage e = entries[id];
        if (e.payee != permission.issuer && admin != permission.issuer) revert Unauthorized();
        return FHE.sealoutput(e.amountEnc, permission.sealingKey);
    }

    /// @notice Returns all entry IDs for a given payee.
    function getPayeeEntries(address payee) external view returns (uint256[] memory) {
        return payeeEntries[payee];
    }

    /// @notice Transfer admin role.
    function transferAdmin(address newAdmin) external onlyAdmin {
        admin = newAdmin;
    }
}