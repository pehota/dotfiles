-- Extra autostart processes.
-- o.launch_on_start("my-service")

-- Night light by IP-based location (ported from autostart.conf).
o.launch_on_start(os.getenv("HOME") .. "/.config/hypr/auto-nightlight.sh")
