-- Mage AoE Radar: finer distance to a mob from coarse range checks + the player's own exact position.
-- The game hides the mob's position but gives ours (UnitPosition("player") works in the open world on Forever).
-- Each range answer ("within 10 yd" / "beyond 20 yd") is a soft ring around where we stand; as we move, the rings
-- from different spots cross where the mob is. A small particle filter keeps ~100 guesses of the mob's position.
-- Method as described by the Distance to Target addon (MIT, measured ~0.5 yd median error on Forever); own code.
-- Pure Lua (only math.*), so tools/ui_test.lua can run it offline.
local _, FR = ...

local N = 60             -- guesses per mob (perf plan: 100 -> 60)
local SIGMA = 0.5        -- yd: softness of a range edge (measured +-0.5 yd flip noise)
local DRIFT = 1          -- yd/s: a mob wandering
local RUN, RUN_SHARE = 7, 0.1   -- yd/s: some guesses assume it runs (chasing / fleeing)
FR.REACH = 2.25          -- item / spell checks flip this far past their nominal yards, centre to centre (mob hitbox)

local exp, sqrt, cos, sin, log, random, pi = math.exp, math.sqrt, math.cos, math.sin, math.log, math.random, math.pi

local function gauss()   -- Box-Muller
  return sqrt(-2 * log(1 - random())) * cos(2 * pi * random())
end

local function sig(z)
  if z > 30 then return 1 elseif z < -30 then return 0 end
  return 1 / (1 + exp(-z))
end

function FR.NewFilter() return { x = {}, y = {}, w = {}, nx = {}, ny = {}, ds = {}, n = 0 } end   -- buffers reused: no garbage per step

local function seed(pf, px, py, lo, hi)
  lo, hi = math.max(0, lo), math.max(lo + 0.5, hi)
  for i = 1, N do
    local r, a = lo + random() * (hi - lo), random() * 2 * pi
    pf.x[i], pf.y[i], pf.w[i] = px + r * cos(a), py + r * sin(a), 1 / N
  end
  pf.n = N
end

-- One step. px, py = our position; dt = seconds since the last step; edges = flat list { edgeYd, inRange, ... }
-- (centre-to-centre yards); lo / hi = a coarse bracket to seed from. Returns the median centre distance.
function FR.FilterStep(pf, px, py, dt, edges, lo, hi)
  if pf.n == 0 then seed(pf, px, py, lo, hi) end
  local xs, ys, ws = pf.x, pf.y, pf.w
  -- predict: every guess drifts a little, a share of them as if the mob were running
  for i = 1, N do
    local s = (random() < RUN_SHARE and RUN or DRIFT) * dt
    xs[i], ys[i] = xs[i] + gauss() * s, ys[i] + gauss() * s
  end
  -- weigh by how well each guess fits every range answer
  local total = 0
  for i = 1, N do
    local dx, dy = xs[i] - px, ys[i] - py
    local d, w = sqrt(dx * dx + dy * dy), ws[i]
    for k = 1, #edges, 2 do
      local e, inside = edges[k], edges[k + 1]
      w = w * (inside and sig((e - d) / SIGMA) or sig((d - e) / SIGMA))
    end
    ws[i], total = w, total + w
  end
  if total < 1e-12 then   -- every guess contradicts the answers (mob teleported, plate reused): start over
    seed(pf, px, py, lo, hi)
    return (lo + hi) / 2
  end
  -- resample (systematic) so the guesses gather where the answers agree
  local nx, ny, ds = pf.nx, pf.ny, pf.ds
  local step, u, c, j = total / N, random() * total / N, ws[1], 1
  for i = 1, N do
    while u > c and j < N do j = j + 1; c = c + ws[j] end
    nx[i], ny[i] = xs[j], ys[j]
    u = u + step
  end
  for i = 1, N do
    xs[i], ys[i], ws[i] = nx[i], ny[i], 1 / N
    local dx, dy = nx[i] - px, ny[i] - py
    ds[i] = sqrt(dx * dx + dy * dy)
  end
  table.sort(ds)
  return ds[N / 2]
end
