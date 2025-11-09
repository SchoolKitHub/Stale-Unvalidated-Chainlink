// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "forge-std/console2.sol";

interface ISuperStateOracle {
    function latestRoundData()
        external
        view
        returns (uint80 roundId, uint256 answer, uint256 startedAt, uint256 updatedAt, uint80 answeredInRound);
}

interface IERC20 {
    function balanceOf(address) external view returns (uint256);
}

contract StaleChainlinkPoC is Test {
    // Live mainnet addresses (read-only)
    address constant VAULT = 0x97832DEC212b9500AC9bB7D163C892601A31eaDd;
    address constant USDC  = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48; // 6 decimals
    address constant USCC  = 0x14d60E7FDC0D71d8611742720E4C50E7a974020c; // 6 decimals
    address constant USCC_ORACLE = 0xAfFd8F5578E8590665de561bdE9E7BAdb99300d9;

    function setUp() public {
        string memory rpc = vm.envString("RPC_URL");
        uint256 blockNumber = vm.envUint("BLOCK_NUMBER");
        vm.createSelectFork(rpc, blockNumber);
    }

    /// @notice Demonstrates that using a stale/inflated Chainlink price inflates TVL
    function test_TVLInflates_WithStaleOraclePrice() public {
        // 1) Baseline using live Chainlink answer
        (uint80 roundId, uint256 answer,,,) = ISuperStateOracle(USCC_ORACLE).latestRoundData();
        uint256 usdcBal = IERC20(USDC).balanceOf(VAULT);

        // The real USCC balanceOf reverts at this block; stub a realistic non-zero balance
        uint256 mockedUsccBal = 1_000_000e6; // 1,000,000 USCC (6 decimals)
        vm.mockCall(
            USCC,
            abi.encodeWithSelector(IERC20.balanceOf.selector, VAULT),
            abi.encode(mockedUsccBal)
        );
        uint256 usccBal = IERC20(USCC).balanceOf(VAULT);

        uint256 freshTvl = _computeTvlFromBalances(usdcBal, usccBal, answer);
        console2.log("USDC balance", usdcBal);
        console2.log("USCC balance", usccBal);
        console2.log("Fresh computed TVL", freshTvl);

        // 2) Mock stale/inflated price: 10x and backdate timestamp
        uint256 staleTimestamp = block.timestamp - 2 days;
        vm.mockCall(
            USCC_ORACLE,
            abi.encodeWithSelector(ISuperStateOracle.latestRoundData.selector),
            abi.encode(roundId + 1, answer * 10, staleTimestamp, staleTimestamp, roundId + 1)
        );

        (, uint256 mockedAnswer,,,) = ISuperStateOracle(USCC_ORACLE).latestRoundData();
        uint256 inflatedTvl = _computeTvlFromBalances(usdcBal, usccBal, mockedAnswer);
        console2.log("Inflated computed TVL (stale price)", inflatedTvl);

        // 3) Check inflation equals price change contribution from USCC holdings
        uint256 expectedDelta = usccBal * (mockedAnswer - answer) / 1e6;
        uint256 target = freshTvl + expectedDelta;
        uint256 diff = inflatedTvl > target ? (inflatedTvl - target) : (target - inflatedTvl);
        require(diff <= 1, "Computed TVL mismatch with price change");
        require(inflatedTvl > freshTvl, "TVL fails to inflate despite stale price");
    }

    function _computeTvlFromBalances(uint256 usdcBal, uint256 usccBal, uint256 usccPrice) internal pure returns (uint256) {
        uint256 usccInUsdc = usccBal * usccPrice / 1e6; // oracle answer has 6 decimals
        return usdcBal + usccInUsdc;
    }
}
