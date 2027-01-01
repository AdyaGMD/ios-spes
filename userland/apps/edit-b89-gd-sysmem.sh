#!/bin/sh
# b89-gd-sysmem: test Geometry Dash with FD_MESA_DEBUG=sysmem vs b88 gmem (all72.img)
g="$M/System/Library/Extensions/NegroniGL.bundle"
printf 'GeometryJump\n' > "$g/apps.local"
printf 'FD_MESA_DEBUG=sysmem\n' > "$g/env"
chmod 644 "$g/env" "$g/apps.local"
cat "$g/env"
cat "$M/private/var/db/negronimetal/env"
