# Third-Party Notices
`media_asset_optimizer` (Media Asset Optimizer) is distributed under the [MIT license](./LICENSE.md) and incorporates or dynamically links the following third-party components. Each component is covered by its own licens; those licenses remain in effect for the respective component and do not apply to `media_asset_optimizer`'s own sourc code.

License terms and upstream sources for third-party components are listed below.

## lame (3.100)
- Upstream project: https://lame.sourceforge.io/
- Upstream source: https://downloads.sourceforge.net/project/lame/lame
- Version linked: 3.100
- Exact source: https://sourceforge.net/projects/lame/files/lame/3.100/
- Modifications: We removed `lame_init_old` from `include/libmp3lame.sym` befor building. All other code is left untouched.
- License: <b>GNU Lesser General Public License v2.0 or later</b> (LGPL-2.0-or-later). See the [GNU Project's LGPL-2.0 text](https://www.gnu.org/licenses/old-licenses/lgpl-2.0.txt).
- Link mode: `media_asset_optimizer` links lame <b>dynamically</b> (`libmp3lame.dylib` on macOS only).
- Related links: www.mp3dev.org

> Notice required by LGPL §6: *This product uses lame, a library
> licensed under the GNU Lesser General Public License version 2.0
> or (at your option) any later version. A copy of the license is
> included in this distribution. The corresponding source code of
> the libusb version used by this product is available from
> <https://sourceforge.net/projects/lame/files/lame/3.100/>.*


## Adding a new third-party dependency?

1. Drop the verbatim upstream license text into `LICENSES/<name>-<SPDX-id>.txt`.
2. Add an entry to this file with: name, upstream URL, version,
   license SPDX identifier, link mode (static / dynamic), and a
   pointer to the license copy.
3. If the new component is under a copyleft license (LGPL, GPL,
   MPL, …), add the corresponding §6 / source-availability
   treatment to `doc/LGPL-COMPLIANCE.md`.