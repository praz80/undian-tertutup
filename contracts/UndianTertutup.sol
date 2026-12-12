// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {FHE, ebool, euint8, externalEuint8} from "@fhevm/solidity/lib/FHE.sol";
import {ZamaEthereumConfig} from "@fhevm/solidity/config/ZamaConfig.sol";

/// @title Undian Tertutup (The Sealed Draw)
/// @notice A 1-10 guessing game where the player's pick AND the winning
/// number stay encrypted end to end. Built for Zama Season 5 -
/// Confidential Gaming. No token, no betting: just a draw that anyone
/// can verify and nobody can spy on.
/// @dev Three FHE operations carry the whole game:
/// 1. encrypted input  - the pick arrives as ciphertext (externalEuint8)
/// 2. encrypted random - the draw is generated inside the contract
/// 3. encrypted compare- win/lose is computed without decrypting either side
/// Each player can user-decrypt only their own result handle.
contract UndianTertutup is ZamaEthereumConfig {
    struct Round {
        bool closed;
        euint8 draw; // encrypted winning number, 1-10, never revealed
        address[] players;
    }

    uint256 public currentRound;
    mapping(uint256 => Round) private _rounds;
    mapping(uint256 => mapping(address => euint8)) private _picks;
    mapping(uint256 => mapping(address => ebool)) private _results;
    mapping(uint256 => mapping(address => bool)) public hasPlayed;

    event RoundJoined(uint256 indexed round, address indexed player);
    event RoundClosed(uint256 indexed round, uint256 playerCount);

    constructor() {
        currentRound = 1;
    }

    /// @notice Join the current round with an encrypted pick (1-10).
    /// @dev Picks outside 1-10 are silently clamped to 0 (which can never
    /// match a 1-10 draw) using encrypted comparison + select, so the
    /// contract never branches on a plaintext value.
    function joinRound(externalEuint8 encryptedPick, bytes calldata inputProof) external {
        Round storage round = _rounds[currentRound];
        require(!round.closed, "round closed");
        require(!hasPlayed[currentRound][msg.sender], "already played");

        euint8 pick = FHE.fromExternal(encryptedPick, inputProof);
        ebool inRange = FHE.and(FHE.ge(pick, FHE.asEuint8(1)), FHE.le(pick, FHE.asEuint8(10)));
        euint8 validPick = FHE.select(inRange, pick, FHE.asEuint8(0));

        _picks[currentRound][msg.sender] = validPick;
        hasPlayed[currentRound][msg.sender] = true;
        round.players.push(msg.sender);

        FHE.allowThis(validPick);
        emit RoundJoined(currentRound, msg.sender);
    }

    /// @notice Close the current round: draw the encrypted winning number
    /// and compute every player's encrypted win/lose result.
    /// @dev Anyone may close a round with at least one player (demo flow);
    /// the draw is a full-range encrypted random euint8 reduced mod 10 and
    /// shifted to 1-10 (randBounded only accepts powers of two; mod-10 of a
    /// uniform byte has a negligible bias: 256 = 25*10 + 6). The draw
    /// handle is allowed to nobody but this contract.
    function closeRound() external {
        Round storage round = _rounds[currentRound];
        require(!round.closed, "round closed");
        require(round.players.length > 0, "no players");

        euint8 draw = FHE.add(FHE.rem(FHE.randEuint8(), 10), FHE.asEuint8(1));
        round.draw = draw;
        round.closed = true;
        FHE.allowThis(draw);

        for (uint256 i = 0; i < round.players.length; i++) {
            address player = round.players[i];
            ebool won = FHE.eq(_picks[currentRound][player], draw);
            _results[currentRound][player] = won;
            FHE.allowThis(won);
            FHE.allow(won, player); // only the owner can open their result
        }

        emit RoundClosed(currentRound, round.players.length);
        currentRound += 1;
    }

    /// @notice Encrypted result handle for a player in a round.
    /// @dev Returns the zero handle until the round is closed. Only the
    /// player themselves holds decryption permission (FHE.allow above).
    function myResult(uint256 round, address player) external view returns (ebool) {
        return _results[round][player];
    }

    function playerCount(uint256 round) external view returns (uint256) {
        return _rounds[round].players.length;
    }

    function isClosed(uint256 round) external view returns (bool) {
        return _rounds[round].closed;
    }
}
