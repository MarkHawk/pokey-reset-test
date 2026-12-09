-- mame_check.lua: run pokeyreset in MAME (a800 / a800xl), save both result screens and the
-- sweep data, then exit. See tools/mame_check.sh. Uses only the program's own memory.
--   PRT_OUT  folder for sweep.txt, bz.txt and timing.txt (snapshots go to -snapshot_directory)
local out = os.getenv("PRT_OUT") or "."
local mem = manager.machine.devices[":maincpu"].spaces["program"]
local function rd(a) return mem:read_u8(a) end
local function now() return manager.machine.time:as_double() end

-- addresses from build/pokeyreset.lbl and the zero-page map in src/pokeyreset.s
local A = {}
for ln in io.lines(os.getenv("PRT_LBL")) do
  local a, n = ln:match("al%s+(%x+)%s+%.(%S+)")
  if a then A[n] = tonumber(a, 16) end
end
local SCREEN, STATBUF = 0x3C00, 0x3B00
local TR, NENT = 0x9D, 0xA5

local select_field
for _, port in pairs(manager.machine.ioport.ports) do
  for name, f in pairs(port.fields) do
    if name:match("Select$") then select_field = f end
  end
end

local stage, t_bz, t_res, hold = 0, nil, nil, 0
local tl = io.open(out .. "/timing.txt", "w")
local function log(s) tl:write(string.format("%10.3f %s\n", now(), s)); tl:flush() end
log("start" .. (select_field and "" or " (no Select key found)"))

local function dump()
  local f = io.open(out .. "/sweep.txt", "w")
  f:write("# pokeyreset sweep v1 (from MAME memory): clock main n alt altn others\n")
  for i = 0, 240 do
    f:write(string.format("%d %02X %d %02X %d %d\n", 20 + i, rd(A.sv1 + i), rd(A.sn1 + i),
      rd(A.sv2 + i), rd(A.sn2 + i), rd(A.snx + i)))
  end
  f:close()
  local b = io.open(out .. "/bz.txt", "w")
  local tr = rd(TR) + 256 * rd(TR + 1) + 65536 * rd(TR + 2) + 16777216 * rd(TR + 3)
  b:write(string.format("trials %d\n", tr))
  for i = 0, rd(NENT) - 1 do
    local n = rd(A.e_n0 + i) + 256 * rd(A.e_n1 + i) + 65536 * rd(A.e_n2 + i) + 16777216 * rd(A.e_n3 + i)
    b:write(string.format("%02X %02X %02X %d %d\n", rd(A.e_r1 + i), rd(A.e_r2 + i), rd(A.e_r3 + i),
      rd(A.e_c + i) == 1 and 219 or 221, n))
  end
  b:close()
end

emu.register_frame_done(function()
  if stage == 0 and rd(STATBUF) == 0x22 then        -- "BATTLEZONE MODE" on the status line
    t_bz = now(); log("sweep done, Battlezone mode starts"); stage = 1
  elseif stage <= 1 and rd(SCREEN + 23 * 40) == 0x33 and rd(SCREEN) == 0x22 then
    t_res = now(); log("results screen"); dump(); stage = 2; hold = 0
  elseif stage == 2 then
    hold = hold + 1
    if hold == 30 then manager.machine.video:snapshot(); log("snapshot results") end
    if hold == 40 and select_field then select_field:set_value(1) end
    if hold == 50 and select_field then select_field:clear_value() end
    if hold == 120 then manager.machine.video:snapshot(); log("snapshot raw data"); stage = 3 end
  elseif stage == 3 then
    tl:close(); manager.machine:exit()
  end
end)
