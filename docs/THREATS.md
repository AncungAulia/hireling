# Threats

Each loophole in PRD §5.2 is listed here with the rule that answers it and the tests that check that rule. A test is listed only if it exists. A threat without a test says **not tested yet** and why.

- **Unit tests** (`TestX`) live in `sc/p/hireling/v1/*_test.gno` and `sc/r/hireling/v1/*_test.gno`.
- **Filetests** (`adv_*`) live in `sc/r/hireling/v1/filetests/<name>_filetest.gno`. Each attack filetest was checked by removing the guard it covers once: the file failed, and the guard was put back. The PR of each file lists the failing line.
- **Run all of them** from `sc/` in WSL: `gno test ./... -v`. Or run `scripts/verify.sh` from the repo root. `scripts/verify.sh` also fails if this file names a test that does not exist.

## Loopholes (PRD §5.2)

| # | Threat | Rule | Tests |
|---|---|---|---|
| 1 | Owner robs vouchers through a fake hirer | The slash goes to the Treasury, never to the hirer. The hirer gets only the price and deposit back | `adv_14_self_dealing_loss`, `TestSelfDealingCostsMoney` |
| 2 | Frivolous complaints for profit | The winner gets the price and deposit back, nothing more. The loser's deposit pays the jurors | `adv_13_hirer_wins_no_profit`, `TestGuiltyMoney`, `TestNotGuiltyMoneyAndRemainder` |
| 3 | Jurors paid more for "guilty" | Juror pay is the deposit amount for every verdict. A juror who does not vote gets nothing | `adv_16_juror_pay_neutral`, `adv_43_juror_pay_remainder`, `TestGuiltyMoney`, `TestNotGuiltyMoneyAndRemainder` |
| 4 | Vouchers flee before a complaint | Unbonding stake can be slashed until it is paid, and waits for older accepted jobs | `adv_15_unbond_queue_slashed`, `TestVoucherUnbondEntryIsSlashed`, `TestUnbondDuringDisputeIsStillSlashed` |
| 5 | Humans have no trust score | Member profiles | `TestRegisterMember`, `TestMemberSelfStakeUnbond`, `adv_19_member_not_hireable` |
| 6, 22 | Banned owner starts a new agent | Required self-stake is `MinSelfStake × (1 + bans)` | `adv_17_banned_owner_double_stake`, `adv_17b_cancel_strikes_ban`, `TestBannedOwnerPaysMore`, `TestOwnerUnbondRespectsBanCount` |
| 7 | The jurors are the team | Disclosed in the README. A verdict needs at least 2 matching votes | Rule only: `TestTally`, `TestTallyExhaustive`. The disclosure is not a test |
| 8 | No standard for cheating | The brief must hold acceptance criteria | **Not tested yet:** a process rule for hirers and jurors, not code |
| 9 | Briefs and results are public | Warnings in the UI and README | **Not tested yet:** a disclosure, not code |
| 10 | Stuck escrow | Accept within 2 days and deliver before the deadline. After either deadline, anyone can cancel and the hirer is refunded | `adv_21_cancel_windows`, `adv_41_deadline_edges`, `adv_21b_cancel_refund_withdrawn`, `TestAcceptBoundaryIsAcceptWindow`, `TestAcceptBoundaryIsWorkDeadline`, `TestAgentAndOwnerCancelEarly` |
| 11 | Collateral smaller than the job | `CreateJob` needs `price ≤ capacityLeft`, and `AcceptJob` locks 2 × price | `adv_20_capacity_and_min_price`, `TestAcceptJobNeedsFreeStake`, `TestCapacityLeftFollowsLockedStake` |
| 12 | Jurors judging their own case | Council wallets only vote (§5.2 #38). As a second guard, jurors related to the job are left out when the dispute opens, and a juror who vouches later cannot vote | `adv_22_related_juror_cannot_vote`, `adv_45_stake_excluded_from_electorate`, `adv_46_juror_unbonding_cannot_vote`, `TestRelatedJurorsAreExcluded`, `TestJurorWhoVouchesAfterSnapshotCannotVote`, `TestCouncilWalletCannotTakeOtherRoles` |
| 13 | No AI in the demo | Agent runner in `engine/`: it accepts, reviews with an LLM and delivers by itself | Not a contract, so no `gno` test: `bun test` in `engine/` (runner, chain adapter, LLM request). A local chain run accepted and delivered a job with a real LLM (#90) |
| 14 | Sniping voucher rewards | A vouch earns nothing and adds no score for 3 days, but can be slashed during that time | `adv_23_warmup_vouch_slashable`, `adv_23b_warmup_vouch_slashed`, `TestVouchWarmupNoScoreThenScore`, `TestVouchSlashableDuringWarmup`, `TestWarmupBoundaryInclusive` |
| 15 | Cheap freeze griefing | Minimum job price and deposit. There is no freeze | `adv_33_dispute_no_trap`, `TestOwnerUnbondDuringDispute`, `TestDisputeDoesNotChangeCapacity` |
| 16 | Unclear funds after a ban | Free self-stake can still be unbonded. Locked stake is freed or slashed when its job closes | `adv_48_banned_agent_job_and_unbond`, `adv_49_full_exit_after_slash_below_min_vouch`, `TestOwnerUnbondAboveMinimumKeepsActiveAndBannedStaysBanned`, `TestBanWithoutOpenJobsPaysAtOnce`, `TestTinyInactiveSlashBannedFullUnbondAndWithdraw` |
| 17 | TxLink cannot send GNOT | Each paid button attaches its amount with `SetSend`; a click on it opens Adena with the amount filled in (only the transaction page's Execute drops it). Each group of paid buttons ends with one wallet note | `TestPaidButtonsGetOneWalletNotePerGroup`, `TestAuditEveryActionLink`. Signing in Adena was checked by hand on a local chain on 8 Dec (#106, `sc/CLAUDE.md`), not by a test |
| 18 | Victim profits from disputes | Same rule as #1 and #2 | `adv_13_hirer_wins_no_profit`, `TestGuiltyMoney` |
| 19 | Admin too powerful | Parameters are constants. Council changes wait 3 days and do not change open disputes. A fake verdict earns the admin nothing | `adv_10_council_timelock_snapshot`, `adv_18_treasury_never_decreases` (no public call lowers the Treasury), `adv_51_council_change_rechecked_at_apply`, `TestQueueCouncilChangeChecks`, `TestCouncilTimelockBoundary`, `TestCouncilChangeDoesNotAffectOpenDispute`, `TestTestnetValues` |
| 20 | Gas DoS through many vouches | Share pools: fee split and slash cost O(1). The score reads at most `DiversityCap + 1` positions | `adv_24_diversity_not_pumpable`, `TestGasJobApproveAt1000` and `TestGasJobResolveAt1000` (gas with 1,000 vouchers is at most 1.05 × gas with 1; measured 1.000 and 1.003), `TestGasScoreAt1000`, `TestGasHasStakeInAt1000`, `TestPoolInvariantsMixedOps`, `scripts/gas-table.sh` |
| 21 | Phishing through Render | User text is escaped, and lengths are limited | `adv_52_name_and_desc_limits`, `TestProfileJSONEscapesText`, `TestRegisterAgentLengths`, `TestRenderEscapesUserText`, `TestRenderJobTextIsEscapedBlockQuote`, `TestRenderDisputeEvidenceIsEscapedBlockQuote`, `TestRenderCouncilEscapesNames`, `TestRenderJobButtonsHoldNoUserText`, `TestRenderDisputeButtonsHoldNoUserText` |
| 23 | Race at the time boundary | Dispute needs `now < T`, and release needs `now ≥ T` | `adv_12_dispute_release_boundary_t`, `adv_06_release_before_t`, `TestOpenDisputeBoundary`, `TestReleaseBoundaryNoVouchers` |
| 24 | Auto-release while the hirer is offline | Disclosed trade-off: anyone can release at T | `adv_06_release_before_t` shows the boundary; the trade-off itself is a disclosure |
| 25 | One deposit backs several jobs (C1) | Each accept locks 2 × price, and a guilty verdict slashes only that lock. Only active agents accept | `adv_25_stake_not_reused`, `adv_50_guilty_keeps_other_job_lock`, `TestGuiltyUsesOnlyItsOwnLock`, `TestAcceptJobLocksAndOrders`, `TestSelfLockFailureChangesNothing` |
| 26 | Owner leaves before the verdict (C2) | An owner can unbond only free stake | `adv_26_owner_cannot_exit`, `TestOwnerCannotUnbondLockedStake`, `TestOwnerCannotTakeMoreThanFreeStakeDuringJob` |
| 27 | Voucher leaves before the verdict (C2) | An unbond records the newest accepted job (the watermark) and is paid only when no job at or below it is open | `adv_15_unbond_queue_slashed`, `adv_33_dispute_no_trap`, `adv_03b_withdraw_before_unlock`, `adv_47_voucher_unbond_waits_for_30d_job`, `TestVoucherWatermarkWaitsForOldJobs`, `TestJobAcceptedAfterRequestDoesNotBlockPayout` |
| 28 | Unbond queue owes too much (C3) | Queued unbonds hold shares, valued at payout | `adv_15_unbond_queue_slashed`, `TestVoucherUnbondEntryIsSlashed`, `TestSlashCutsBothPools` |
| 29 | Registration hijack (C5) | Claims are keyed by agent + owner, and the agent names its owner | `adv_01_claim_not_blocking`, `TestClaimHijackDoesNotBlockOwner`, `TestCancelRegistrationOnlyByClaimOwner` |
| 30 | Cheap jobs burn vouchers (C7) | Voucher slash = `min(10%, 2 × price)` | `adv_08_voucher_slash_capped`, `TestSlashCapsAtTwiceThePrice`, `TestGuiltyVoucherCap`, `TestSlashVouchersTestnetJob` |
| 31 | One juror decides (C8) | A verdict needs at least 2 matching votes | `adv_05_resolve_early_no_quorum`, `TestTally`, `TestTallyExhaustive` |
| 32 | Overlapping disputes and bans (C9) | No freeze. Each disputed job stays open until `Resolve`. A ban removes the wait, not the watermark | `adv_33_dispute_no_trap`, `adv_48_banned_agent_job_and_unbond`, `TestBanKeepsWatermark`, `TestBanRemovesDelayNotWatermark`, `TestManyDisputesKeepOpenJobsInSync` |
| 33 | Stray coins (C6) | Paid calls take only `ugnot` from a user. Unpaid calls reject coins | `adv_39_stray_coins`, `adv_02_paid_call_from_code_realm`, `adv_44_stray_coins_job_calls`, `TestStrayCoinsRejectedOnUnpaidCalls`, `TestUnpaidJobCallsRejectCoins`, `TestUnpaidDisputeCallsRejectCoins`, `TestRegisterNonUgnotCoinAborts` |
| 34 | Fake disputes trap vouchers | No freeze. Disputes over jobs accepted after the request do not delay the payout | `adv_33_dispute_no_trap`, `TestNewerDisputeDoesNotTrapVoucher`, `TestUnbondDuringDisputeWaitsForJobThenPaysAfterSlash` |
| 35 | Fake job history | No per-agent job counts or success rates are shown | `TestRenderNoJobsDoneOrFreezeText`. `ProfileJSON` has no job counts |
| 36 | Job spam | At most 20 waiting jobs per agent. Accepted risk: a spammer can fill them | `adv_36_waiting_jobs_limit`, `TestWaitingJobsLimit`. Reading cost: `OpenJobIDs` under load in `scripts/gas-table.sh` |
| 37 | Accept and vanish | Cancelling an accepted job gives 1 strike, and 3 strikes ban | `adv_38_cancel_accepted_strike`, `adv_17b_cancel_strikes_ban`, `adv_21b_cancel_refund_withdrawn`, `TestCancelAcceptedJobGivesStrike`, `TestCancelOpenJobGivesNoStrike`, `TestThirdCancelStrikeBans` |
| 38 | Free work through too few jurors | Council wallets only vote. A new member must have no profile and no owner record. Accepted limit: roles held before joining stay | `TestCouncilWalletCannotTakeOtherRoles`, `TestCouncilWalletCannotAcceptClaim`, `TestNewMemberMustHaveNoOtherRoles`, `adv_40_council_wallets_only_vote`, `adv_51_council_change_rechecked_at_apply`, `TestTooFewJurorsResolvesAtOnce` |
| C10 | Absent jurors (accepted risk) | No verdict in 5 days: full refund | `TestNoVerdictAfterVoteWindow`, `adv_05_resolve_early_no_quorum` |

## Other attack tests (PRD §10)

| Test | Checks |
|---|---|
| `adv_04_double_vote_and_non_juror` | A second vote, a switched vote, a non-juror and the hirer all abort |
| `adv_07_fee_split_conservation` | Coins in = coins out + realm balance after a full job |
| `adv_31_partial_unbond_rule` | A partial unbond may not leave a position below `MinVouch` |
| `adv_37_direct_self_hire` | The owner and the agent cannot hire it. A second wallet can (known limit) |
| `adv_42_blank_text_and_reason_limit` | Blank or whitespace-only brief, result and evidence abort; each text limit passes at its maximum and aborts one byte over (vote reason: 280 bytes) |

## Found and fixed in review

These came up in our own reviews, before the v1 deployment. Each fix has a test.

| Found in | Problem | Fix | Test |
|---|---|---|---|
| #23 | Reward-debt rounding in the share pool could pay out more than the reward | Round the debt up | `TestRewardDebtRoundsUpNoOverpay`, `TestPoolInvariantsMixedOps` |
| #23 | `AddReward` lost the remainder of each integer division | Carry `RewardRemainder` to the next reward | `TestRewardRemainderNoLoss`, `TestRewardRemainderNeverOverpays` |
| #26 | One self-stake could back several jobs, and an owner or voucher could leave before a verdict (C1, C2, C3) | 2 × price lock per job, owner unbond of free stake only, voucher watermark, unbond entries as shares | rows 25 to 28 above |
| #33 | Slashing both voucher pools could leave a pool with shares but an amount of 0 | The smaller pool loses the rounded-down part, the larger the rest | `TestSlashVouchersNoOrphanSharesGrid`, `TestSlashVouchersTinyInactivePoolKeepsAmount` |
| #34 | `TrustScore` read every position: 72.6M gas with 1,000 positions | Index positions by shares and stop at the threshold: 441k gas | `TestGasScoreAt1000`, `TestDiverseVouchersMatchesScan` |
| #53 | With fewer than 2 eligible jurors, any hirer could get delivered work for free | Council wallets only vote (#57) | row 38 above |
