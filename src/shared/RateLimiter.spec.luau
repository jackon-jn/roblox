--!strict
-- Headless spec for RateLimiter (`lune run test`).
local RateLimiter = require(script.Parent.RateLimiter)

return function()
	-- A full bucket allows exactly perSecond calls at one instant, then refuses.
	local burst = RateLimiter.new(3)
	for i = 1, 3 do
		assert(burst:allow("a", 0), `call {i} of the burst should pass`)
	end
	assert(not burst:allow("a", 0), "4th call at the same instant should be refused")

	-- An empty bucket refills one call per 1/perSecond seconds.
	local refill = RateLimiter.new(2)
	refill:allow("a", 0)
	refill:allow("a", 0)
	assert(not refill:allow("a", 0.4), "0.4s is less than one refill")
	assert(refill:allow("a", 0.5), "0.5s refills one call")
	assert(not refill:allow("a", 0.5), "only one call was refilled")

	-- A long wait never stores more than perSecond calls.
	local cap = RateLimiter.new(2)
	cap:allow("a", 0)
	for i = 1, 2 do
		assert(cap:allow("a", 100), `refilled call {i} should pass`)
	end
	assert(not cap:allow("a", 100), "bucket never exceeds 2")

	-- One key spamming does not use up another key's calls.
	local keys = RateLimiter.new(1)
	assert(keys:allow("a", 0) and not keys:allow("a", 0), "a is used up")
	assert(keys:allow("b", 0), "b has its own bucket")

	-- forget() resets a key to a full bucket.
	keys:forget("a")
	assert(keys:allow("a", 0), "a is full again after forget")

	-- A non-positive rate is a programming error.
	assert(not pcall(RateLimiter.new, 0), "perSecond 0 should error")
end
