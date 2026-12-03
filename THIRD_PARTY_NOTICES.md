# Third-Party Notices
`media_asset_optimizer` (Media Asset Optimizer) is distributed under the [MIT license](./LICENSE) and incorporates or dynamically links the following third-party components. Each component is covered by its own license; those licenses remain in effect for the respective component and do not apply to `media_asset_optimizer`'s own source code.

License terms and upstream sources for third-party components are listed below.

## lame (3.100)
lame and its uses are covered by and licensed under the <b>GNU Lesser General Public License v2.0 or later</b>
- Copyright: Copyright (c) 1999 Mark Taylor. [lame.h](./doc/lame.h)
- Upstream project: https://lame.sourceforge.io/
- Upstream source: https://downloads.sourceforge.net/project/lame/lame
- Version linked: 3.100
- Exact source: https://sourceforge.net/projects/lame/files/lame/3.100/. Also available via a [written offer](./doc/WRITTEN_OFFER.txt) under LGPL 2.0-or-later
- Modifications: None. The LAME source tree is unmodified. Linking uses a separate exported-symbol list, [libmp3lame.sym](./native_libs/macOS/third_party/lame/libmp3lame.sym), which is the upstream list without the stale `lame_init_old` entry that LAME 3.100's headers already make private.
- License: <b>GNU Lesser General Public License v2.0 or later</b> (LGPL-2.0-or-later). See the [GNU Project's LGPL-2.0 text](https://www.gnu.org/licenses/old-licenses/lgpl-2.0.txt).
- Link mode: `media_asset_optimizer` links lame <b>dynamically</b> (`libmp3lame.dylib` on macOS only).
- Related links: www.mp3dev.org

> Notice required by LGPL §6: *This product uses lame, a library
> licensed under the GNU Lesser General Public License version 2.0
> or (at your option) any later version. [A copy of the license](./doc/COPYING) is
> included in this distribution. The corresponding source code of
> the lame version used by this product is available from
> <https://sourceforge.net/projects/lame/files/lame/3.100/>.*

## libvpx (1.16.0)
- License: BSD-3-Clause License
- Copyright: Copyright (c) 2010, The WebM Project authors. All rights reserved.
- Source: https://github.com/webmproject/libvpx/archive/refs/tags/v1.16.0.tar.gz
- License URL: https://www.webmproject.org/license/software/
- License text: [BSD-3-Clause](./doc/bsd-3/libvpx.md)

libvpx is licensed under the BSD-style license. You may use, redistribute, and modify the software under the terms of the BSD-3-Clause License.

## libwebm (1.0.0.32)
- License: BSD-3-Clause License
- Copyright: Copyright (c) 2010, Google Inc. All rights reserved.
- Source: https://github.com/webmproject/libwebm/archive/refs/tags/libwebm-1.0.0.32.tar.gz
- License URL: https://www.webmproject.org/license/software/
- License text: [BSD-3-Clause](./doc/bsd-3/libwebm.md)

libwebm is licensed under the BSD-style license. You may use, redistribute, and modify the software under the terms of the BSD-3-Clause License.

## libopus (1.6.1)
- License: BSD-3-Clause License
- Copyright: Copyright 2001-2023 Xiph.Org, Skype Limited, Octasic, Jean-Marc Valin, Timothy B. Terriberry, CSIRO, Gregory Maxwell, Mark Borgerding, Erik de Castro Lopo, Mozilla, Amazon
- Source: https://downloads.xiph.org/releases/opus/opus-1.6.1.tar.gz
- License URL: https://opus-codec.org/license/
- License text: [BSD-3-Clause](./doc/bsd-3/libopus.md)

### Specification
The specification is freely available as part of IETF RFC 6716. The RFC includes the reference implementation, which is available under the three-clause BSD license (see below).

### Implementation
Both the reference implementation and the revised implementations on opus-codec.org are available under the three-clause BSD license. This BSD license is compatible with all common open source and commercial software licenses.

## libogg (1.3.5)
- License: BSD-3-Clause License
- Copyright: Copyright (c) 2002, Xiph.org Foundation
- Source: https://downloads.xiph.org/releases/ogg/libogg-1.3.5.tar.gz
- License URL: https://www.xiph.org/licenses/bsd/
- License text: [BSD-3-Clause](./doc/bsd-3/libogg.md)

libogg is licensed under the BSD-style license. You may use, redistribute, and modify the software under the terms of the BSD-3-Clause License.

## libvorbis (1.3.7)
- License: BSD-3-Clause License
- Copyright: Copyright (c) 2002-2020 Xiph.org Foundation
- Source: https://downloads.xiph.org/releases/vorbis/libvorbis-1.3.7.tar.gz
- License URL: https://github.com/xiph/vorbis/blob/main/COPYING
- License text: [BSD-3-Clause](./doc/bsd-3/libvorbis.md)

## Adding a new third-party dependency?

1. Drop the verbatim upstream license text into `doc/` (for example, `doc/bsd-3/<name>.md`).
2. Add an entry to this file with: name, upstream URL, version,
   license SPDX identifier, link mode (static / dynamic), and a
   pointer to the license copy.
3. If the new component is under a copyleft license (LGPL, GPL,
   MPL, …), add the corresponding §6 / source-availability
   treatment to `doc/`. Ensure to update the [written offer](./doc/WRITTEN_OFFER.txt) appropriately or add a new one.