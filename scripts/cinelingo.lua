--[[
  CineLingo v6 — Custom OSC replacing MPV default
  
  Replicates MPV's default bottombar layout:
    Row 1: [play] [skip back] [skip fwd] [time] ━━seekbar━━ [time] [audio] [sub] [vol] [fs]
  Plus CineLingo additions:
    [CC toggle] [Audio lang dropdown] [Subtitle lang dropdown] [cue count] [export] [API setup]
    
  Mouse-clickable. Auto-show/hide on mouse movement.
]]
local mp = require("mp")
local utils = require("mp.utils")
local assdraw = require("mp.assdraw")

mp.commandv("set", "osc", "no")

-- ─── Platform Detection ──────────────────────────────────────────
local is_windows = package.config:sub(1,1) == "\\"
local sep = is_windows and "\\" or "/"
local function pathjoin(...) return table.concat({...}, sep) end

local home = os.getenv("HOME") or os.getenv("USERPROFILE") or ""
local appdata = os.getenv("APPDATA") or pathjoin(home, ".config")
local tmpdir = os.getenv("TEMP") or os.getenv("TMPDIR") or "/tmp"

-- ─── Paths & Backend ──────────────────────────────────────────────
local script_dir = mp.get_script_directory() or ""
local backend_dir = ""
local search_paths = {
  (script_dir:match("(.+)[/\\]scripts$") or "")..sep.."backend",
  pathjoin(home, ".local", "share", "cinelingo", "backend"),
  script_dir..sep..".."..sep.."backend",
}
if is_windows then
  table.insert(search_paths, 2, pathjoin(appdata, "cinelingo", "backend"))
end
for _, p in ipairs(search_paths) do
  local f = io.open(p..sep.."server.js", "r")
  if f then f:close(); backend_dir = p; break end
end

local BACKEND = "http://127.0.0.1:9457"
local SUBS_PATH = pathjoin(tmpdir, "cinelingo-subs.srt")

-- ─── Mouse ────────────────────────────────────────────────────────
local mouse_x, mouse_y = 0, 0

-- ─── State ────────────────────────────────────────────────────────
local state = {
  active=false, configured=false, backend_running=false,
  cue_count=0, subs_loaded=false,
  bar_visible=false, menu_open=false, menu_mode=nil,
  paused=true, duration=0, position=0, muted=false, volume=100,
  title="", fullscreen=false,
  -- Track info (for default OSC features)
  audio_tracks=0, audio_track=0,
  sub_tracks=0, sub_track=0,
  playlist_count=0, playlist_pos=0,
  cache_used="",
}

local LANGS = {
  {c="auto",n="Auto-detect"},{c="en",n="English"},{c="en-gb",n="EN (British)"},
  {c="es",n="Spanish"},{c="fr",n="French"},{c="de",n="German"},
  {c="it",n="Italian"},{c="pt",n="Portuguese"},{c="ru",n="Russian"},
  {c="zh",n="Chinese"},{c="ja",n="Japanese"},{c="ko",n="Korean"},
  {c="ar",n="Arabic"},{c="hi",n="Hindi"},{c="tr",n="Turkish"},{c="fa",n="Persian"},
}
local SRCS = {
  {c="",n="Auto"},{c="en",n="English"},{c="en-gb",n="EN British"},
  {c="es",n="Spanish"},{c="fr",n="French"},{c="de",n="German"},
  {c="ru",n="Russian"},{c="ja",n="Japanese"},{c="ko",n="Korean"},
  {c="zh",n="Chinese"},{c="ar",n="Arabic"},{c="fa",n="Persian"},
}

local tgt_i=1; local src_i=2; local menu_cur=1; local last_cc=0
local btns = {}; local hide_tmr = nil

-- ─── HTTP ─────────────────────────────────────────────────────────
local function http(m, path, body)
  local a={"curl","-s","--max-time","3","-X",m}
  if body then a[#a+1]="-H";a[#a+1]="Content-Type: application/json";a[#a+1]="-d";a[#a+1]=body end
  a[#a+1]=BACKEND..path
  local r=mp.command_native({name="subprocess",capture_stdout=true,capture_stderr=true,playback_only=false,args=a})
  if r and r.stdout and r.stdout~="" then local ok,d=pcall(utils.parse_json,r.stdout);if ok then return d end end; return nil
end

local function start_backend()
  local r=http("GET","/status"); if r then state.backend_running=true;state.configured=r.configured;return true end
  if backend_dir=="" then return false end
  local node = is_windows and "node.exe" or "node"
  mp.command_native_async({name="subprocess",playback_only=false,capture_stdout=false,capture_stderr=false,detach=true,
    args={node, pathjoin(backend_dir, "server.js")}})
  -- Wait for backend to come up
  local sleep_args
  if is_windows then sleep_args = {"powershell","-Command","Start-Sleep -Milliseconds 300"}
  else sleep_args = {"sleep","0.3"} end
  for i=1,20 do mp.command_native({name="subprocess",playback_only=false,args=sleep_args})
    local r2=http("GET","/status"); if r2 then state.backend_running=true;state.configured=r2.configured;return true end
  end; return false
end

local function load_config()
  local r=http("GET","/config"); if not r then return end; state.configured=r.hasApiKey
  for i,l in ipairs(LANGS) do if l.c==(r.targetLang or"auto") then tgt_i=i;break end end
  for i,l in ipairs(SRCS) do if l.c==(r.sourceLang or"en") then src_i=i;break end end
end

-- ─── CineLingo Actions ───────────────────────────────────────────
local function api_dialog()
  local prov, key, asr_key

  if is_windows then
    -- Windows: PowerShell input dialogs
    local r = mp.command_native({name="subprocess",playback_only=false,capture_stdout=true,
      args={"powershell","-Command",
        "Add-Type -AssemblyName Microsoft.VisualBasic; "..
        "[Microsoft.VisualBasic.Interaction]::InputBox('Choose provider: type openai or anthropic','CineLingo','openai')"}})
    prov = (r and r.stdout) and r.stdout:gsub("%s+$","") or "openai"

    local lbl = prov=="anthropic" and "Anthropic API Key:" or "OpenAI API Key:"
    r = mp.command_native({name="subprocess",playback_only=false,capture_stdout=true,
      args={"powershell","-Command",
        "Add-Type -AssemblyName Microsoft.VisualBasic; "..
        "[Microsoft.VisualBasic.Interaction]::InputBox('"..lbl.."','CineLingo','')"}})
    key = (r and r.stdout) and r.stdout:gsub("%s+$","") or ""

    if prov=="anthropic" and key~="" then
      r = mp.command_native({name="subprocess",playback_only=false,capture_stdout=true,
        args={"powershell","-Command",
          "Add-Type -AssemblyName Microsoft.VisualBasic; "..
          "[Microsoft.VisualBasic.Interaction]::InputBox('OpenAI Key (for Whisper ASR):','CineLingo','')"}})
      asr_key = (r and r.stdout) and r.stdout:gsub("%s+$","") or ""
    end

  elseif os.getenv("HOME") and os.getenv("HOME"):match("^/Users") then
    -- macOS: osascript dialogs
    local r = mp.command_native({name="subprocess",playback_only=false,capture_stdout=true,
      args={"osascript","-e",
        'set p to button returned of (display dialog "Choose provider" buttons {"OpenAI","Anthropic"} default button "OpenAI")\n'..
        'if p is "Anthropic" then return "anthropic"\nreturn "openai"'}})
    prov = (r and r.stdout) and r.stdout:gsub("%s+$","") or "openai"

    local lbl = prov=="anthropic" and "Anthropic API Key:" or "OpenAI API Key:"
    r = mp.command_native({name="subprocess",playback_only=false,capture_stdout=true,
      args={"osascript","-e",
        'set k to text returned of (display dialog "'..lbl..'" default answer "" with hidden answer)\nreturn k'}})
    key = (r and r.stdout) and r.stdout:gsub("%s+$","") or ""

    if prov=="anthropic" and key~="" then
      r = mp.command_native({name="subprocess",playback_only=false,capture_stdout=true,
        args={"osascript","-e",
          'set k to text returned of (display dialog "OpenAI Key (Whisper ASR):" default answer "" with hidden answer)\nreturn k'}})
      asr_key = (r and r.stdout) and r.stdout:gsub("%s+$","") or ""
    end

  else
    -- Linux: zenity
    local has=mp.command_native({name="subprocess",playback_only=false,capture_stdout=true,args={"which","zenity"}})
    if not has or has.stdout=="" then mp.osd_message("Install zenity:\nsudo apt install zenity",5);return end
    local r=mp.command_native({name="subprocess",playback_only=false,capture_stdout=true,
      args={"zenity","--list","--title=CineLingo Provider","--column=ID","--column=Provider",
        "openai","OpenAI (Whisper + GPT)","anthropic","Anthropic (Whisper + Claude)",
        "--width=400","--height=220","--hide-column=1"}})
    prov = (r and r.stdout) and r.stdout:match("^(%S+)") or "openai"

    local lbl = prov=="anthropic" and "Anthropic API Key:" or "OpenAI API Key:"
    r=mp.command_native({name="subprocess",playback_only=false,capture_stdout=true,
      args={"zenity","--entry","--title=CineLingo","--text="..lbl,"--hide-text","--width=400"}})
    key = (r and r.stdout) and r.stdout:gsub("%s+$","") or ""

    if prov=="anthropic" and key~="" then
      r=mp.command_native({name="subprocess",playback_only=false,capture_stdout=true,
        args={"zenity","--entry","--title=CineLingo","--text=OpenAI Key (Whisper ASR):","--hide-text","--width=400"}})
      asr_key = (r and r.stdout) and r.stdout:gsub("%s+$","") or ""
    end
  end

  if not key or key=="" then mp.osd_message("Cancelled",2); return end
  local body = {provider=prov, apiKey=key}
  if asr_key and asr_key~="" then body.asrApiKey=asr_key end
  local res=http("POST","/configure",utils.format_json(body))
  state.configured=(res and res.success); mp.osd_message(state.configured and"✓ Saved"or"✗ Failed",2); draw()
end

local function start_cc()
  local fp=mp.get_property("path"); if not fp then mp.osd_message("No file",2);return end
  if not state.configured then api_dialog();return end
  local sc=SRCS[src_i].c; local tc=LANGS[tgt_i].c
  http("POST","/configure",utils.format_json({sourceLang=sc,targetLang=tc}))
  local r=http("POST","/start",utils.format_json({file=fp,sourceLang=sc~=""and sc or nil,targetLang=tc}))
  if r and r.success then state.active=true;state.cue_count=0;state.subs_loaded=false;last_cc=0
    mp.osd_message("Translating: "..SRCS[src_i].n.." → "..LANGS[tgt_i].n,3)
  else mp.osd_message("Failed: "..(r and r.error or"error"),4) end; draw()
end

local function stop_cc()
  http("POST","/stop"); state.active=false; mp.commandv("sub-remove"); state.subs_loaded=false
  mp.osd_message("Stopped ("..state.cue_count.." cues)",2); draw()
end

local function toggle_cc() if state.active then stop_cc() else start_cc() end end

local function export_srt()
  if state.cue_count==0 then mp.osd_message("No subtitles",2);return end
  local fp=mp.get_property("path")or"v"; local out=fp:gsub("%.[^.]+$","").."_cinelingo.srt"
  local fi=io.open(SUBS_PATH,"r"); if fi then local c=fi:read("*a");fi:close()
    local fo=io.open(out,"w"); if fo then fo:write(c);fo:close();mp.osd_message("Saved: "..out,3) end end
end

-- ─── Time Report ──────────────────────────────────────────────────
mp.add_periodic_timer(1.5, function()
  if not state.active or state.paused then return end
  local pos=mp.get_property_number("time-pos"); if not pos then return end
  local r=http("POST","/report-time",utils.format_json({time=pos}))
  if r then state.cue_count=r.cues or state.cue_count
    if state.cue_count>last_cc then last_cc=state.cue_count
      if not state.subs_loaded then mp.commandv("sub-add",SUBS_PATH,"select");state.subs_loaded=true
      else mp.commandv("sub-reload") end
    end
  end
end)

-- ─── Helpers ──────────────────────────────────────────────────────
local function fmt(s) if not s or s<0 then return"00:00"end; s=math.floor(s)
  local h=math.floor(s/3600);local m=math.floor((s%3600)/60);local ss=s%60
  if h>0 then return string.format("%d:%02d:%02d",h,m,ss) end; return string.format("%02d:%02d",m,ss) end

local function btn(x1,y1,x2,y2,act,extra)
  btns[#btns+1]={x1=x1,y1=y1,x2=x2,y2=y2,act=act,idx=extra}
end

-- ─── Draw ─────────────────────────────────────────────────────────
function draw()
  local w,h = mp.get_osd_size()
  if not w or w==0 then mp.set_osd_ass(0,0,"");return end
  if not state.bar_visible and not state.menu_open then mp.set_osd_ass(0,0,"");return end

  local a = assdraw.ass_new()
  btns = {}

  -- ─── Scale: bigger in fullscreen or large windows ───────────
  local sc = 1.0
  if h > 800 then sc = h / 720 end  -- Scale up proportionally
  if sc > 2.0 then sc = 2.0 end     -- Cap at 2x

  local pad = math.floor(8 * sc)     -- Bottom padding
  local bar_h = math.floor(80 * sc)
  local seek_h = math.floor(12 * sc)
  local row_h = math.floor(32 * sc)
  local by = h - bar_h - pad
  local seek_y = by + math.floor(4 * sc)
  local r1_y = by + seek_h + math.floor(10 * sc)
  local r2_y = r1_y + row_h + math.floor(4 * sc)

  -- Font sizes
  local fs_big = math.floor(24 * sc)     -- Play button
  local fs_med = math.floor(16 * sc)     -- Skip icons, volume
  local fs_sm = math.floor(14 * sc)      -- Time, labels
  local fs_xs = math.floor(12 * sc)      -- Small text
  local fs_xxs = math.floor(10 * sc)     -- Tiny labels
  local fs_title = math.floor(13 * sc)   -- Title

  -- Button sizes
  local btn_h = math.floor(24 * sc)
  local gap = math.floor(8 * sc)

  -- ─── Background ─────────────────────────────────────────────
  local grad_h = math.floor(40 * sc)
  a:new_event(); a:pos(0, by - grad_h)
  a:append(string.format("{\\1c&H000000&\\1a&HE0&\\bord0\\shad0\\p1}m 0 0 l %d 0 l %d %d l 0 %d{\\p0}", w, w, grad_h, grad_h))
  a:new_event(); a:pos(0, by)
  a:append(string.format("{\\1c&H0D0D0D&\\1a&H50&\\bord0\\shad0\\p1}m 0 0 l %d 0 l %d %d l 0 %d{\\p0}", w, w, bar_h + pad, bar_h + pad))

  -- ─── Seekbar ────────────────────────────────────────────────
  local pct = (state.duration > 0) and (state.position / state.duration) or 0
  local sbx1 = math.floor(12*sc); local sbx2 = w - math.floor(12*sc); local sb_w = sbx2 - sbx1

  a:new_event(); a:pos(sbx1, seek_y)
  a:append(string.format("{\\1c&H444444&\\1a&H40&\\bord0\\p1}m 0 0 l %d 0 l %d %d l 0 %d{\\p0}", sb_w, sb_w, seek_h, seek_h))
  local played = math.floor(sb_w * pct)
  if played > 0 then
    a:new_event(); a:pos(sbx1, seek_y)
    a:append(string.format("{\\1c&HE87D48&\\bord0\\p1}m 0 0 l %d 0 l %d %d l 0 %d{\\p0}", played, played, seek_h, seek_h))
  end
  if played > 0 then
    local hx = sbx1 + played; local hy = seek_y + seek_h/2; local hs = math.floor(8*sc)
    a:new_event(); a:pos(hx, hy)
    a:append(string.format("{\\1c&HFFFFFF&\\bord0\\p1}m 0 -%d l %d 0 l 0 %d l -%d 0{\\p0}", hs, hs, hs, hs))
  end
  btn(sbx1, seek_y - math.floor(8*sc), sbx2, seek_y + seek_h + math.floor(8*sc), "seek")

  -- ─── Row 1: Playback Controls ───────────────────────────────
  local x = math.floor(14*sc)
  local mid1 = r1_y + math.floor(row_h/2) - 2  -- vertical center of row 1

  -- Play/Pause
  local pp_w = math.floor(28*sc)
  a:new_event(); a:pos(x + pp_w/2, mid1)
  a:append(string.format("{\\fn\\fs%d\\1c&HFFFFFF&\\bord0\\shad0\\an5}%s", fs_big, state.paused and "▶" or "⏸"))
  btn(x, r1_y, x + pp_w, r1_y + btn_h, "pp"); x = x + pp_w + gap

  -- Skip back
  local sk_w = math.floor(22*sc)
  a:new_event(); a:pos(x + sk_w/2, mid1)
  a:append(string.format("{\\fn\\fs%d\\1c&HCCCCCC&\\bord0\\an5}⏪", fs_med))
  btn(x, r1_y, x + sk_w, r1_y + btn_h, "skipb"); x = x + sk_w + gap

  -- Skip forward
  a:new_event(); a:pos(x + sk_w/2, mid1)
  a:append(string.format("{\\fn\\fs%d\\1c&HCCCCCC&\\bord0\\an5}⏩", fs_med))
  btn(x, r1_y, x + sk_w, r1_y + btn_h, "skipf"); x = x + sk_w + gap + math.floor(4*sc)

  -- Time elapsed
  a:new_event(); a:pos(x, r1_y + math.floor(4*sc))
  a:append(string.format("{\\fnmonospace\\fs%d\\1c&HDDDDDD&\\bord1\\3c&H000000&}%s", fs_sm, fmt(state.position)))
  x = x + math.floor(75*sc)

  -- Title
  local title = state.title ~= "" and state.title or (mp.get_property("filename") or "")
  local max_chars = math.floor(w / (8 * sc))
  if #title > max_chars then title = title:sub(1, max_chars - 3) .. "..." end
  a:new_event(); a:pos(x, r1_y + math.floor(5*sc))
  a:append(string.format("{\\fn\\fs%d\\1c&H999999&\\bord1\\3c&H000000&}%s", fs_title, title))

  -- Right side of row 1
  local rx = w - math.floor(14*sc)
  local icon_w = math.floor(28*sc)

  -- Fullscreen
  rx = rx - icon_w; a:new_event(); a:pos(rx + icon_w/2, mid1)
  a:append(string.format("{\\fn\\fs%d\\1c&HCCCCCC&\\bord0\\an5}%s", math.floor(18*sc), state.fullscreen and "⊟" or "⛶"))
  btn(rx, r1_y, rx + icon_w, r1_y + btn_h, "fs"); rx = rx - gap

  -- Volume
  local vi = state.muted and "🔇" or (state.volume < 30 and "🔈" or (state.volume < 70 and "🔉" or "🔊"))
  rx = rx - icon_w; a:new_event(); a:pos(rx + icon_w/2, mid1)
  a:append(string.format("{\\fn\\fs%d\\1c&HCCCCCC&\\bord0\\an5}%s", fs_med, vi))
  btn(rx, r1_y, rx + icon_w, r1_y + btn_h, "mute"); rx = rx - gap

  -- Subtitle track
  local trk_w = math.floor(55*sc)
  local sub_txt = string.format("🗨 %s/%d", state.sub_track > 0 and tostring(state.sub_track) or "-", state.sub_tracks)
  rx = rx - trk_w; a:new_event(); a:pos(rx + 2, r1_y + math.floor(4*sc))
  a:append(string.format("{\\fn\\fs%d\\1c&HBBBBBB&\\bord1\\3c&H000000&}%s", fs_sm, sub_txt))
  btn(rx, r1_y, rx + trk_w, r1_y + btn_h, "sub"); rx = rx - gap

  -- Audio track
  local aud_txt = string.format("🔈 %s/%d", state.audio_track > 0 and tostring(state.audio_track) or "-", state.audio_tracks)
  rx = rx - trk_w; a:new_event(); a:pos(rx + 2, r1_y + math.floor(4*sc))
  a:append(string.format("{\\fn\\fs%d\\1c&HBBBBBB&\\bord1\\3c&H000000&}%s", fs_sm, aud_txt))
  btn(rx, r1_y, rx + trk_w, r1_y + btn_h, "aud"); rx = rx - gap

  -- Time remaining
  local rem = state.duration - state.position
  local rem_w = math.floor(70*sc)
  rx = rx - rem_w; a:new_event(); a:pos(rx, r1_y + math.floor(4*sc))
  a:append(string.format("{\\fnmonospace\\fs%d\\1c&HDDDDDD&\\bord1\\3c&H000000&}-%s", fs_sm, fmt(rem > 0 and rem or 0)))

  -- ─── Row 2: CineLingo Controls ──────────────────────────────
  local sep_margin = math.floor(12*sc)
  a:new_event(); a:pos(sep_margin, r2_y - math.floor(3*sc))
  a:append(string.format("{\\1c&H333333&\\bord0\\p1}m 0 0 l %d 0 l %d 1 l 0 1{\\p0}", w - sep_margin*2, w - sep_margin*2))

  x = math.floor(14*sc)
  local mid2 = r2_y + math.floor(btn_h/2) - 1

  -- CC Toggle
  local ccw = math.floor(78*sc)
  local ccbg = state.active and "\\1c&H2D6B3D&\\1a&H20&" or "\\1c&H333333&\\1a&H40&"
  a:new_event(); a:pos(x, r2_y)
  a:append(string.format("{%s\\bord0\\p1}m 0 0 l %d 0 l %d %d l 0 %d{\\p0}", ccbg, ccw, ccw, btn_h, btn_h))
  a:new_event(); a:pos(x + ccw/2, mid2)
  local ccc = state.active and "\\1c&H90FFB0&" or "\\1c&HCCCCCC&"
  a:append(string.format("{\\fn\\fs%d%s\\bord0\\an5\\b1}%s", fs_sm, ccc, state.active and "● CC" or "○ CC"))
  btn(x, r2_y, x + ccw, r2_y + btn_h, "cc"); x = x + ccw + gap

  -- Audio Language (CineLingo)
  local alw = math.floor(95*sc)
  a:new_event(); a:pos(x, r2_y)
  a:append(string.format("{\\1c&H2A2A2A&\\1a&H30&\\bord0\\p1}m 0 0 l %d 0 l %d %d l 0 %d{\\p0}", alw, alw, btn_h, btn_h))
  a:new_event(); a:pos(x + math.floor(4*sc), r2_y + 1)
  a:append(string.format("{\\fn\\fs%d\\1c&H777777&\\bord1\\3c&H000000&}FROM", fs_xxs))
  a:new_event(); a:pos(x + math.floor(4*sc), r2_y + math.floor(12*sc))
  a:append(string.format("{\\fn\\fs%d\\1c&HDDDDDD&\\bord1\\3c&H000000&}%s ▾", fs_xs, SRCS[src_i].n))
  btn(x, r2_y, x + alw, r2_y + btn_h, "src"); x = x + alw + math.floor(3*sc)

  a:new_event(); a:pos(x, r2_y + math.floor(5*sc))
  a:append(string.format("{\\fn\\fs%d\\1c&H555555&\\bord1\\3c&H000000&}→", fs_sm)); x = x + math.floor(18*sc)

  -- Subtitle Language (CineLingo)
  local slw = math.floor(110*sc)
  a:new_event(); a:pos(x, r2_y)
  a:append(string.format("{\\1c&H2A2A2A&\\1a&H30&\\bord0\\p1}m 0 0 l %d 0 l %d %d l 0 %d{\\p0}", slw, slw, btn_h, btn_h))
  a:new_event(); a:pos(x + math.floor(4*sc), r2_y + 1)
  a:append(string.format("{\\fn\\fs%d\\1c&H777777&\\bord1\\3c&H000000&}TO", fs_xxs))
  a:new_event(); a:pos(x + math.floor(4*sc), r2_y + math.floor(12*sc))
  a:append(string.format("{\\fn\\fs%d\\1c&HDDDDDD&\\bord1\\3c&H000000&}%s ▾", fs_xs, LANGS[tgt_i].n))
  btn(x, r2_y, x + slw, r2_y + btn_h, "tgt"); x = x + slw + gap + math.floor(4*sc)

  -- Cue count
  if state.active then
    a:new_event(); a:pos(x, r2_y + math.floor(5*sc))
    a:append(string.format("{\\fn\\fs%d\\1c&H50D080&\\bord1\\3c&H000000&}%d cues", fs_xs, state.cue_count))
    x = x + math.floor(60*sc)
  end

  -- Right side row 2
  rx = w - math.floor(14*sc)

  -- API setup
  local apw = math.floor(36*sc)
  rx = rx - apw
  a:new_event(); a:pos(rx, r2_y)
  a:append(string.format("{\\1c&H2A2A2A&\\1a&H30&\\bord0\\p1}m 0 0 l %d 0 l %d %d l 0 %d{\\p0}", apw, apw, btn_h, btn_h))
  a:new_event(); a:pos(rx + apw/2, mid2)
  local apc = state.configured and "\\1c&HBBBBBB&" or "\\1c&HFF6666&"
  a:append(string.format("{\\fn\\fs%d%s\\bord0\\an5}⚙", math.floor(16*sc), apc))
  btn(rx, r2_y, rx + apw, r2_y + btn_h, "api"); rx = rx - gap

  -- Export
  local exw = math.floor(36*sc)
  rx = rx - exw
  a:new_event(); a:pos(rx, r2_y)
  a:append(string.format("{\\1c&H2A2A2A&\\1a&H30&\\bord0\\p1}m 0 0 l %d 0 l %d %d l 0 %d{\\p0}", exw, exw, btn_h, btn_h))
  a:new_event(); a:pos(rx + exw/2, mid2)
  a:append(string.format("{\\fn\\fs%d\\1c&HBBBBBB&\\bord0\\an5}💾", math.floor(15*sc)))
  btn(rx, r2_y, rx + exw, r2_y + btn_h, "exp")

  -- ─── Menu ───────────────────────────────────────────────────
  if state.menu_open then draw_menu(a, w, h) end

  mp.set_osd_ass(w, h, a.text)
end

-- ─── Language Menu ────────────────────────────────────────────────
function draw_menu(a, w, h)
  local items = state.menu_mode=="src" and SRCS or LANGS
  local title = state.menu_mode=="src" and "Audio Language (CineLingo)" or "Subtitle Language (CineLingo)"

  -- Scale menu too
  local ms = 1.0; if h > 800 then ms = h / 720 end; if ms > 2.0 then ms = 2.0 end
  local mw=math.floor(280*ms); local ih=math.floor(28*ms); local mh=(#items*ih)+math.floor(48*ms)
  local mx=math.floor((w-mw)/2); local my=math.floor((h-mh)/2)
  local mfs = math.floor(16*ms)
  local ifs = math.floor(15*ms)

  a:new_event(); a:pos(0,0)
  a:append(string.format("{\\1c&H000000&\\1a&H80&\\bord0\\p1}m 0 0 l %d 0 l %d %d l 0 %d{\\p0}",w,w,h,h))
  a:new_event(); a:pos(mx, my)
  a:append(string.format("{\\1c&H151520&\\1a&H06&\\bord1\\3c&H555555&\\shad0\\p1}m 0 0 l %d 0 l %d %d l 0 %d{\\p0}", mw, mw, mh, mh))
  a:new_event(); a:pos(mx+math.floor(14*ms), my+math.floor(10*ms))
  a:append(string.format("{\\fn\\fs%d\\1c&HE87D48&\\bord0\\b1}%s", math.floor(18*ms), title))

  local ci = state.menu_mode=="src" and src_i or tgt_i
  for i, item in ipairs(items) do
    local iy = my + math.floor(42*ms) + (i-1) * ih
    if i == menu_cur then
      a:new_event(); a:pos(mx+4, iy)
      a:append(string.format("{\\1c&HE87D48&\\1a&HB0&\\bord0\\p1}m 0 0 l %d 0 l %d %d l 0 %d{\\p0}", mw-8, mw-8, ih-2, ih-2))
    end
    a:new_event(); a:pos(mx+math.floor(16*ms), iy+math.floor(4*ms))
    local c = (i==ci) and "\\1c&H50D080&\\b1" or ((i==menu_cur) and "\\1c&HFFFFFF&" or "\\1c&HBBBBBB&")
    a:append(string.format("{\\fn\\fs%d%s\\bord1\\3c&H000000&}%s%s", ifs, c, (i==ci) and "● " or "   ", item.n))
    btn(mx, iy, mx+mw, iy+ih, "mi", i)
  end
  a:new_event(); a:pos(mx+math.floor(14*ms), my+mh-math.floor(16*ms))
  a:append(string.format("{\\fn\\fs%d\\1c&H666666&\\bord1\\3c&H000000&}↑↓ Enter  Esc  Click to select", math.floor(11*ms)))
end

-- ─── Click Handler ────────────────────────────────────────────────
local function on_click()
  local mx, my = mouse_x, mouse_y
  local w = mp.get_osd_size()

  for _, b in ipairs(btns) do
    if mx>=b.x1 and mx<=b.x2 and my>=b.y1 and my<=b.y2 then
      if b.act=="pp" then mp.commandv("cycle","pause")
      elseif b.act=="skipb" then mp.commandv("seek","-10","relative")
      elseif b.act=="skipf" then mp.commandv("seek","10","relative")
      elseif b.act=="cc" then toggle_cc()
      elseif b.act=="src" then
        if state.active then mp.osd_message("Stop CC first",2)
        else state.menu_mode="src";menu_cur=src_i;state.menu_open=true;draw() end
      elseif b.act=="tgt" then
        if state.active then mp.osd_message("Stop CC first",2)
        else state.menu_mode="tgt";menu_cur=tgt_i;state.menu_open=true;draw() end
      elseif b.act=="api" then api_dialog()
      elseif b.act=="exp" then export_srt()
      elseif b.act=="mute" then mp.commandv("cycle","mute")
      elseif b.act=="fs" then mp.commandv("cycle","fullscreen")
      elseif b.act=="aud" then mp.commandv("cycle","audio")
      elseif b.act=="sub" then mp.commandv("cycle","sub")
      elseif b.act=="seek" then
        if w and w>0 and state.duration>0 then
          local sbx1=10; local sb_w=w-20
          local pct=math.max(0,math.min(1,(mx-sbx1)/sb_w))
          mp.commandv("seek",pct*state.duration,"absolute")
        end
      elseif b.act=="mi" then
        if state.menu_mode=="tgt" then tgt_i=b.idx;mp.osd_message("Subtitle: "..LANGS[tgt_i].n,2)
        elseif state.menu_mode=="src" then src_i=b.idx;mp.osd_message("Audio: "..SRCS[src_i].n,2) end
        state.menu_open=false;draw()
      end
      show_bar(); return
    end
  end
  if state.menu_open then state.menu_open=false;draw()
  else mp.commandv("cycle","pause") end
end

-- ─── Bar Visibility ───────────────────────────────────────────────
function show_bar()
  state.bar_visible=true; draw()
  if hide_tmr then hide_tmr:kill() end
  hide_tmr=mp.add_timeout(3.5, function()
    if not state.menu_open then state.bar_visible=false;draw() end
  end)
end

-- ─── Navigation ───────────────────────────────────────────────────
local function nup() if not state.menu_open then return end; local it=state.menu_mode=="src"and SRCS or LANGS; menu_cur=menu_cur-1;if menu_cur<1 then menu_cur=#it end;draw() end
local function ndn() if not state.menu_open then return end; local it=state.menu_mode=="src"and SRCS or LANGS; menu_cur=menu_cur+1;if menu_cur>#it then menu_cur=1 end;draw() end
local function nsel() if not state.menu_open then return end
  if state.menu_mode=="tgt" then tgt_i=menu_cur;mp.osd_message("Subtitle: "..LANGS[tgt_i].n,2)
  elseif state.menu_mode=="src" then src_i=menu_cur;mp.osd_message("Audio: "..SRCS[src_i].n,2) end
  state.menu_open=false;draw() end
local function ncls() if state.menu_open then state.menu_open=false;draw() end end

-- ─── Bindings ─────────────────────────────────────────────────────
mp.add_forced_key_binding("MBTN_LEFT","cl-click",on_click)
mp.add_forced_key_binding("MBTN_LEFT_DBL","cl-dbl",function() mp.commandv("cycle","fullscreen") end)
mp.add_forced_key_binding("mouse_move","cl-move",function()
  local pos=mp.get_property_native("mouse-pos")
  if pos then mouse_x=pos.x;mouse_y=pos.y end; show_bar()
end)
mp.add_key_binding("UP","cl-up",nup,{repeatable=true})
mp.add_key_binding("DOWN","cl-dn",ndn,{repeatable=true})
mp.add_key_binding("ENTER","cl-sel",nsel)
mp.add_key_binding("ESC","cl-cls",ncls)

-- ─── Observe Properties ──────────────────────────────────────────
mp.observe_property("pause","bool",function(_,v) state.paused=v;if state.bar_visible then draw()end end)
mp.observe_property("time-pos","number",function(_,v) if v then state.position=v end;if state.bar_visible then draw()end end)
mp.observe_property("duration","number",function(_,v) if v then state.duration=v end end)
mp.observe_property("mute","bool",function(_,v) state.muted=v end)
mp.observe_property("volume","number",function(_,v) if v then state.volume=v end end)
mp.observe_property("fullscreen","bool",function(_,v) state.fullscreen=v end)
mp.observe_property("media-title","string",function(_,v) if v then state.title=v end end)
mp.observe_property("osd-width","number",function() if state.bar_visible then draw()end end)
mp.observe_property("osd-height","number",function() if state.bar_visible then draw()end end)

-- Track info
local function update_tracks()
  local tracks = mp.get_property_native("track-list") or {}
  local ac,sc=0,0; local at,st=0,0
  for _,t in ipairs(tracks) do
    if t.type=="audio" then ac=ac+1; if t.selected then at=ac end end
    if t.type=="sub" then sc=sc+1; if t.selected then st=sc end end
  end
  state.audio_tracks=ac; state.audio_track=at
  state.sub_tracks=sc; state.sub_track=st
end
mp.observe_property("track-list/count","number",update_tracks)
mp.register_event("file-loaded",update_tracks)
mp.observe_property("aid","string",update_tracks)
mp.observe_property("sid","string",update_tracks)
mp.observe_property("playlist-count","number",function(_,v) if v then state.playlist_count=v end end)
mp.observe_property("playlist-pos","number",function(_,v) if v then state.playlist_pos=v end end)

-- ─── Init ─────────────────────────────────────────────────────────
mp.add_timeout(0.5,function() start_backend() end)
mp.register_event("file-loaded",function()
  state.subs_loaded=false;last_cc=0
  if not state.backend_running then start_backend() end
  load_config(); show_bar()
  mp.osd_message(state.configured and"CineLingo loaded — click CC"or"Click ⚙ to setup API key",4)
end)

mp.msg.info("CineLingo v6 — custom OSC with translation")
