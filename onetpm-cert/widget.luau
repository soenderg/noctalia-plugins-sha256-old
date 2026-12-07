--!nonstrict
-- OneTPM Cert bar widget: an icon whose color reflects the SSH certificate held
-- by the OneTPM agent.
--   ok_color      certificate valid for longer than warn_hours
--   warn_color    certificate expires within warn_hours
--   expired_color certificate expired, missing, or agent unreachable
-- Left click re-checks immediately. Right click opens a terminal running
-- `onetpmctl agent regen` (it prompts for the CA passphrase), then re-checks.

local COMMAND_TIMEOUT_MS = 10000
local REGEN_TIMEOUT_MS = 10 * 60 * 1000

-- Noctalia itself usually has no SSH_AUTH_SOCK, so the socket is passed in
-- explicitly. The shell prints one line per fact:
--   rc <n>          exit code of `ssh-add -L` (2 = agent unreachable)
--   ca <fingerprint> signing CA fingerprint (starts a new certificate)
--   id <key id>     certificate Key ID
--   exp <epoch>     certificate expiry (or "exp forever")
local SCRIPT = [[
export SSH_AUTH_SOCK="%s"
keys=$(ssh-add -L 2>/dev/null); echo "rc $?"
printf '%%s\n' "$keys" | grep -- -cert | ssh-keygen -L -f - 2>/dev/null | while IFS= read -r l; do
  case "$l" in
    *"Signing CA: "*) set -- ${l#*Signing CA: }; echo "ca $2" ;;
    *"Key ID: "*) echo "id ${l#*Key ID: }" ;;
    *"Valid: forever"*) echo "exp forever" ;;
    *"Valid: "*" to "*) echo "exp $(date -d "${l##* to }" +%%s)" ;;
    *"Valid: before "*) echo "exp $(date -d "${l##*before }" +%%s)" ;;
  esac
done
]]

local state = { kind = "pending" } -- pending | no-agent | missing | cert
local busy = false
local regenRunning = false

local function cfg(key, fallback)
  local v = noctalia.getConfig(key)
  if v == nil or v == "" then
    return fallback
  end
  return v
end

local function formatDuration(seconds)
  seconds = math.max(0, math.floor(seconds))
  local d = seconds // 86400
  local h = (seconds % 86400) // 3600
  local m = (seconds % 3600) // 60
  if d > 0 then
    return string.format("%dd %dh", d, h)
  elseif h > 0 then
    return string.format("%dh %dm", h, m)
  end
  return string.format("%dm", m)
end

local function parse(stdout, caFilter)
  local rc = nil
  local best = nil
  local currentCa = nil
  local currentId = nil
  local cas = {} -- distinct signing CAs in the agent, in order seen
  local seenCa = {}
  for line in string.gmatch(stdout or "", "[^\n]+") do
    local tag, rest = string.match(line, "^(%S+)%s?(.*)$")
    if tag == "rc" then
      rc = tonumber(rest)
    elseif tag == "ca" then
      currentCa = rest
      currentId = nil
      if rest ~= "" and not seenCa[rest] then
        seenCa[rest] = true
        table.insert(cas, rest)
      end
    elseif tag == "id" then
      currentId = string.gsub(rest, '^"(.*)"$', "%1")
    elseif tag == "exp" then
      local exp = rest == "forever" and math.huge or tonumber(rest)
      local caOk = caFilter == "" or currentCa == caFilter
      if caOk and exp ~= nil and (best == nil or exp > best.exp) then
        best = { exp = exp, id = currentId or "?", ca = currentCa }
      end
      currentCa = nil
      currentId = nil
    end
  end
  if rc == 2 or rc == nil then
    return { kind = "no-agent" }
  elseif best == nil then
    -- Certificates present but none from the configured CA: list what was found.
    return { kind = "missing", cas = cas }
  end
  return { kind = "cert", exp = best.exp, id = best.id, ca = best.ca }
end

local function render()
  barWidget.setGlyph(cfg("glyph", "spy"))
  barWidget.setText("")

  local warnSeconds = (cfg("warn_hours", 2.0)) * 3600
  local okColor = cfg("ok_color", "on_surface")
  local warnColor = cfg("warn_color", "#f5c542")
  local expiredColor = cfg("expired_color", "error")

  local rows = {}
  local color
  local statusKey

  if state.kind == "pending" then
    color = okColor
    statusKey = nil
  elseif state.kind == "cert" then
    local remaining = state.exp - os.time()
    if remaining <= 0 then
      color, statusKey = expiredColor, "bar.expired"
    elseif remaining <= warnSeconds then
      color, statusKey = warnColor, "bar.expiring"
    else
      color, statusKey = okColor, "bar.ok"
    end
    table.insert(rows, { noctalia.tr("bar.status"), noctalia.tr(statusKey) })
    table.insert(rows, { noctalia.tr("bar.key-id"), state.id })
    if state.ca ~= nil then
      table.insert(rows, { noctalia.tr("bar.ca"), state.ca })
    end
    if state.exp ~= math.huge then
      table.insert(rows, { noctalia.tr("bar.expires"), os.date("%a %d %b %H:%M", state.exp) })
      if remaining > 0 then
        table.insert(rows, { noctalia.tr("bar.remaining"), formatDuration(remaining) })
      end
    end
  else
    color = expiredColor
    statusKey = state.kind == "no-agent" and "bar.no-agent" or "bar.missing"
    if state.cas ~= nil and #state.cas > 0 then
      statusKey = "bar.wrong-ca"
    end
    table.insert(rows, { noctalia.tr("bar.status"), noctalia.tr(statusKey) })
    for _, ca in ipairs(state.cas or {}) do
      table.insert(rows, { noctalia.tr("bar.found-ca"), ca })
    end
  end

  if statusKey ~= nil and statusKey ~= "bar.ok" then
    table.insert(rows, { noctalia.tr("bar.hint"), noctalia.tr("bar.hint-cmd") })
  end

  barWidget.setGlyphColor(color)
  barWidget.setColor(color)
  if #rows > 0 then
    barWidget.setTooltip(rows)
  else
    barWidget.setTooltip(noctalia.tr("bar.title"))
  end
end

local function refresh()
  if busy then
    return
  end
  busy = true
  local socket = string.gsub(cfg("agent_socket", "$XDG_RUNTIME_DIR/onetpm/agent.sock"), '["\\`]', "\\%0")
  local cmd = string.format(SCRIPT, socket)
  noctalia.runAsync(cmd, function(r)
    busy = false
    if r.timedOut then
      state = { kind = "no-agent" }
    else
      state = parse(r.stdout, cfg("ca_fingerprint", ""))
    end
    render()
  end, COMMAND_TIMEOUT_MS)
end

function update()
  refresh()
end

function onClick()
  refresh()
end

local function shq(s)
  return "'" .. string.gsub(tostring(s), "'", "'\\''") .. "'"
end

-- The terminal stays open on failure so the error can be read; on success it
-- closes by itself. Either way the widget re-checks once the window is gone.
function onRightClick()
  if regenRunning then
    return
  end
  regenRunning = true
  local regen = cfg("regen_command", "onetpmctl agent regen")
  local inner = regen .. ' || { echo; echo "Regen failed - press Enter to close"; read _; }'
  local cmd = cfg("terminal", "foot") .. " -e sh -c " .. shq(inner)
  noctalia.runAsync(cmd, function(_)
    regenRunning = false
    refresh()
  end, REGEN_TIMEOUT_MS)
end

function onConfigChanged()
  noctalia.setUpdateInterval(math.max(5, cfg("refresh_interval", 30)) * 1000)
  render()
  refresh()
end

noctalia.setUpdateInterval(math.max(5, cfg("refresh_interval", 30)) * 1000)
render()
refresh()
