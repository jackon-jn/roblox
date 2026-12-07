--!strict
-- Token bucket rate limiter, one bucket per key (usually a Player).
-- Allows `perSecond` calls per second on average, with bursts of up to `perSecond`.
-- `now` is passed in (os.clock() in game code) so specs can control time.
--
--   local limiter = RateLimiter.new(5)
--   if not limiter:allow(player, os.clock()) then return end
--   limiter:forget(player) -- when the player leaves

export type RateLimiter = {
	allow: (self: RateLimiter, key: any, now: number) -> boolean,
	forget: (self: RateLimiter, key: any) -> (),
}

local RateLimiter = {}

function RateLimiter.new(perSecond: number): RateLimiter
	assert(perSecond > 0, "perSecond must be positive")
	local buckets: { [any]: { tokens: number, last: number } } = {}
	local limiter = {}

	function limiter.allow(_self: RateLimiter, key: any, now: number): boolean
		local bucket = buckets[key]
		if not bucket then
			bucket = { tokens = perSecond, last = now }
			buckets[key] = bucket
		end
		bucket.tokens = math.min(perSecond, bucket.tokens + (now - bucket.last) * perSecond)
		bucket.last = now
		if bucket.tokens < 1 then
			return false
		end
		bucket.tokens -= 1
		return true
	end

	function limiter.forget(_self: RateLimiter, key: any)
		buckets[key] = nil
	end

	return limiter :: any
end

return RateLimiter
