def portal():
    sh("sudo apt-get install -y -qq xdg-desktop-portal xdg-desktop-portal-gtk > /dev/null 2>&1; mkdir -p ~/.config/xdg-desktop-portal; printf '[preferred]\ndefault=gtk\n' > ~/.config/xdg-desktop-portal/portals.conf; export XDG_CURRENT_DESKTOP=GNOME; dbus-update-activation-environment DISPLAY XAUTHORITY XDG_CURRENT_DESKTOP HOME; ls /usr/libexec/xdg-desktop-portal*")
    subprocess.Popen("sleep 1; /usr/libexec/xdg-desktop-portal-gtk & sleep 2; /usr/libexec/xdg-desktop-portal -r", shell=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL); time.sleep(5)
def step():
    portal(); back(); click(332,827,1.5); click(362,710,4); shot("dialog"); sh("wmctrl -lG"); shot("x")
step()
