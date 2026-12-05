-- Extra autostart processes.
-- o.launch_on_start("my-service")

-- Night light by IP-based location (ported from autostart.conf).
o.launch_on_start(os.getenv("HOME") .. "/.config/hypr/auto-nightlight.sh")

-- Remote desktop, reachable over Tailscale only. Starts only if the wayvnc
-- config turns authentication on, so it never runs unauthenticated.
local function wayvnc_requires_auth(config_path)
  local config = io.open(config_path)
  if not config then return false end
  local requires_auth = false
  for line in config:lines() do
    local value = line:match("^%s*enable_auth%s*=%s*(.-)%s*$")
    if value then requires_auth = value == "true" end
  end
  config:close()
  return requires_auth
end

local wayvnc_config = os.getenv("HOME") .. "/.config/wayvnc/config"
if wayvnc_requires_auth(wayvnc_config) then
  o.launch_on_start('wayvnc -C "$HOME/.config/wayvnc/config" "$(tailscale ip -4)" 5900')
end
