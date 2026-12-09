# Rewarded video ads, commerce products, Premium and Roblox Plus, 18+ rate

## Rewarded video ads (AdService)

Requirements ([rewarded video ads](https://create.roblox.com/docs/production/promotion/rewarded-video-ads), page stamped 2026-12-09):
creator 13+, account in good standing, two-step verification (2FA) on and ID verified; a public,
unrestricted game with a reviewed and approved Maturity and Compliance (or Content Rating)
Questionnaire and an average of at least 2,000 unique visitors per month; serving enabled in
**Creator Hub → Monetization → Ads → Settings**; a developer product as the reward. Resubmitting the
questionnaire removes ads eligibility until it is reviewed, so resubmit only when an update changes
your answers.

Policy: rewarded video must be Roblox's native format. The DevForum post
[New Advertising Policies & Standards](https://devforum.roblox.com/t/new-advertising-policies-standards/4527365)
(2026-03-20) required all independent rewarded video implementations to migrate by 2026-05-04, after
which they are not permitted, and says rewarded advertising formats are not permitted for under-13
users: show the button only to 13+ players and check `AreAdsAllowed`.

Client — show the button only when an ad is available (check right before showing):

```luau
--!strict
local AdService = game:GetService("AdService")

local function isAdAvailable(): boolean
	local ok, result = pcall(function()
		return AdService:GetAdAvailabilityNowAsync(Enum.AdFormat.RewardedVideo)
	end)
	return ok and result.AdAvailabilityResult == Enum.AdAvailabilityResult.IsAvailable
end

print(isAdAvailable())
```

Server — play the ad; the reward arrives through `ProcessReceipt` like any developer product:

```luau
--!strict
local AdService = game:GetService("AdService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local REWARD_PRODUCT_ID = 1919753834 -- developer product in this universe
local requestAd = Instance.new("RemoteEvent")
requestAd.Name = "RequestRewardedAd"
requestAd.Parent = ReplicatedStorage

local watching: { [Player]: boolean } = {}

requestAd.OnServerEvent:Connect(function(player)
	if watching[player] then
		return
	end
	watching[player] = true
	local ok, result = pcall(function()
		local reward = AdService:CreateAdRewardFromDevProductId(REWARD_PRODUCT_ID)
		return AdService:ShowRewardedVideoAdAsync(player, reward)
	end)
	watching[player] = nil
	requestAd:FireClient(player, ok, result) -- Enum.ShowAdResult.ShowCompleted on success
end)
```

- Protect the character during the ad (lobby/safe zone or pause damage).
- Clearly label "Watch an ad to get X" before each trigger (what the reward is and what the player must
  do); rewards can't be random. Require a deliberate click, grant the reward immediately after the ad
  ends, and never make the ad a progress gate.
- Client: `AdService:RegisterAdOpportunityAsync(button, placementId?)` (in `pcall`) counts how often
  players get the chance to watch, and how often they do, per placement.
  `RegisterDisclosureButton` belongs to ad integrations (immersive ads), not to rewarded video.

## Commerce products (real-world goods)

Eligible creators can sell physical products (e.g. imported from Shopify) with bundled digital
benefits. Prompt with `MarketplaceService:PromptCommerceProductPurchase(player, commerceProductId)`
(a string ID); bundled developer-product benefits are granted through `ProcessReceipt`, avatar items
are granted by Roblox. Check eligibility requirements in the Commerce products docs before building.

## Premium and Roblox Plus

- `player.HasRobloxSubscription` is `true` for players with an active Roblox subscription (use it for
  subscriber perks; `Player.MembershipType` is deprecated). Engagement-based payouts reward subscriber
  playtime automatically — make perks cosmetic/convenience, never pay-to-win.
- **Roblox Plus** subscribers get 10–20% off eligible purchases (Roblox covers the discount; your
  earnings don't drop), free paid private servers (you're still compensated), and free Robux transfers. Since 2026-09-24
  each Plus subscriber gets one free private server per game; the others stop renewing
  ([DevForum post](https://devforum.roblox.com/t/changes-to-roblox-plus-private-server-limits/4739922)).
  Source: [Roblox Plus](https://create.roblox.com/docs/production/monetization/roblox-plus).
- `MarketplaceService:PromptRobloxSubscriptionPurchase(player)` prompts a Roblox Plus sign-up and
  earns a referral payout. `PromptPremiumPurchase` is deprecated.

## US 18+ DevEx rate and age checks

Spend from age-checked 18+ US players in eligible games cashes out at $0.54 per 100 earned Robux instead
of $0.38 (passes, developer products, in-game subscriptions, private servers, and Paid Access in Robux).
Check eligibility in Creator Dashboard; nothing to switch on.

- `player.AgeChecked` (`Enum.AgeCheckStatus.Checked` / `Unchecked`, read-only, replicated) shows whether
  the player completed an age check.
- `player:PromptAgeCheck()` opens the age-check flow (non-yielding). Max one prompt per player per 15
  minutes per session; extra calls are dropped silently, so prompt on a deliberate player action, not on spawn.
- Console and VR can't complete it, and some players can't (parental consent, cooldown). Treat `Unchecked`
  as normal: gate optional rewards behind it, never core gameplay.

```luau
--!strict
local function offerAgeCheck(player: Player)
	if player.AgeChecked == Enum.AgeCheckStatus.Unchecked then
		player:PromptAgeCheck()
	end
end

return offerAgeCheck
```

## Private servers

Enable and price in Creator Dashboard. Detect with `game.PrivateServerId ~= ""` and
`game.PrivateServerOwnerId` (`VIPServerId`/`VIPServerOwnerId` are deprecated). Reserved servers
(`TeleportOptions.ReservedServerId`) also have a non-empty `PrivateServerId` but owner id `0`.
VIP servers now work in every place of the experience: keep the group together by teleporting with
`TeleportOptions.VipServerId = game.PrivateServerId` (see `roblox-best-practices/references/cases/session-flow.md`).

## Analytics for monetization

Log currency sources/sinks with `AnalyticsService:LogEconomyEvent` and purchase funnels with
`LogFunnelStepEvent` (see `roblox-best-practices/references/growth-apis.md`) so you can see which offers convert.
