# How the download's window looks. Read by dmgbuild: https://dmgbuild.readthedocs.io
app = defines["app"]  # noqa: F821 (dmgbuild provides it)
background = defines["background"]  # noqa: F821

files = [app]
symlinks = {"Applications": "/Applications"}
icon = app + "/Contents/Resources/AppIcon.icns"
format = "UDZO"
filesystem = "HFS+"

window_rect = ((200, 200), (640, 428))  # the picture is 640 by 400, plus the title bar
default_view = "icon-view"
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
include_icon_view_settings = True
arrange_by = None
icon_size = 128
text_size = 14
icon_locations = {"Limits.app": (170, 205), "Applications": (470, 205)}
