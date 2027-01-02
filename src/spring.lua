-- Damped springs in plain numbers, moved on by their exact motion, so they feel the same at any frame rate.
-- A spring is { x = where it is, v = its speed }. omega: how fast it swings (radians a second), zeta: 1 comes to
-- rest without passing its goal, less than 1 passes it and settles.
local M = {}

function M.new(x) return { x = x or 0, v = 0 } end

function M.step(s, goal, omega, zeta, dt)
	if dt <= 0 then return s.x end
	local x, v = s.x - goal, s.v
	local e = math.exp(-zeta * omega * dt)
	if zeta < 0.999 then
		local wd = omega * math.sqrt(1 - zeta * zeta)
		local c, sn = math.cos(wd * dt), math.sin(wd * dt)
		s.x = goal + e * (x * c + (v + zeta * omega * x) / wd * sn)
		s.v = e * (v * c - (zeta * omega * v + omega * omega * x) / wd * sn)
	else
		local k = v + omega * x
		s.x = goal + e * (x + k * dt)
		s.v = e * (v - omega * k * dt)
	end
	if math.abs(s.x - goal) < 1e-6 and math.abs(s.v) < 1e-5 then s.x, s.v = goal, 0 end
	return s.x
end

-- The speed that throws a spring at rest out to `size` at most, whatever its omega and zeta.
function M.launch(size, omega, zeta)
	if zeta >= 0.999 then return size * omega * math.exp(1) end
	local root = math.sqrt(1 - zeta * zeta)
	return size * omega * math.exp(zeta / root * math.atan2(root, zeta))
end

-- A set of springs that share omega and zeta: { x, y, z, yaw, pitch, roll, back... }, as named.
function M.set(names, omega, zeta)
	local set = { omega = omega, zeta = zeta, names = names, at = {} }
	for _, n in ipairs(names) do set.at[n] = M.new() end
	return set
end

function M.push(set, name, size)
	local s = set.at[name]
	s.v = s.v + M.launch(size, set.omega, set.zeta)
end

function M.step_set(set, dt)
	for _, n in ipairs(set.names) do M.step(set.at[n], 0, set.omega, set.zeta, dt) end
end

function M.still(set)
	for _, n in ipairs(set.names) do set.at[n].x, set.at[n].v = 0, 0 end
end

return M
