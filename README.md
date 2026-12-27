# earc_route

A Linux kernel module for rooted LG TVs on **webOS 6** (kernel `4.4.84-229.kcl4tv.6`, tested on an OLED C1) that
makes LG's eARC output carry **HBR audio**: 8 channels at 192 kHz. That is the link TrueHD (as MAT, with Atmos)
and full-rate DTS-HD MA / DTS:X need. LG sets the link up as stereo 192 kHz for its own Dolby Digital Plus
pass-through, which is enough for most DTS-HD MA and nothing else.

It is a separate program (GPL-2.0-only): an app opens `/dev/earc_route` and writes `2` to lease the link while it
plays. When no app holds the lease every hook passes through and LG's own apps see nothing different.

Apps that use it: [tvlauncher](https://github.com/Mokto/tvlauncher), [Native Jelly](https://github.com/sostk/native-jelly)
(through its companion app).

## Install

On the TV, as root (a rooted TV with Homebrew Channel), from a copy of this repository or a release:

```sh
sh earc-route-hbr.sh install com.example.app    # app ids whose sandbox gets /dev/earc_route; none = host only
sh earc-route-hbr.sh status
sh earc-route-hbr.sh refresh                    # after installing or first opening an app
sh earc-route-hbr.sh remove
```

`install` copies the module, `earc-route-load.sh` and the script to `/var/lib/webosbrew/earc-route-hbr`, hooks it
into Homebrew Channel's boot scripts, loads the module and creates the node. `remove` undoes all of it; the module
stays loaded, switched off, until the next reboot (the 4.4 build has no exit).

A webOS app sees its own `/dev`, so the node has to exist inside its sandbox (`/var/palm/jail/<app id>/dev`, which
appears the first time the app runs). `install` takes the app ids; `refresh` recreates the nodes.

## Coverage

Built for `4.4.84 SMP preempt mod_unload aarch64` (`out/earc_route-4.4.json`), tested on an **LG OLED C1,
firmware 03.53.45**, with a Sony STR-DN1080 over eARC: DTS-HD MA, DTS:X, TrueHD Atmos. `earc-route-load.sh` refuses
any kernel whose stock modules disagree with the build, and the module checks every instruction it hooks and
refuses to arm on anything else, so other firmware gets no HBR rather than a wrong patch. It runs in the TV's
kernel: use it at your own risk.

Firmware **03.41.00** (LG OLED C1) is accepted too: its code differs only in debug line numbers (`EARC_ALT_SHAPES` in
`target/legacy-audio/target.h`). Checked in QEMU and by player logs on one TV; the receiver's display is not confirmed.

## What the hooks do

While an app holds the lease:

| Hook (LG kernel function + offset) | Effect |
|---|---|
| `AUDIO_SetIecOutEncodedType` | encoded type `arc_type` (6, MAT/HBR) |
| `sndout_earc_output_type` | clears LG's mixing flag |
| `_AUDIO_SetSRCFormat` | keeps 192 kHz / 8 channels |
| `sndout_connect_output+0x94` | LG's bypass connect for the leased renderer |
| `_AUDIO_ConnectOutput_FindOutModule+0xc4` | ES output, `es_ch` channels |
| `_AUDIO_ConnectOutput_FindOutCtrlModule+0x22c` | `es_rate` instead of LG's 48 kHz default |

The parameters (`/sys/module/earc_route/parameters/`) are `enabled`, `arc_type`, `es_out`, `es_ch`, `es_rate` and
the experiment knobs in `core/core.h`; `earc-route-hbr.sh boot` sets `es_ch=8`, `es_rate=192000`, `es_out=1`,
`arc_type=6`.

## Source and build

Two commits of history: the 4.4 target of
[dts_restore_plus](https://github.com/josippapez/dts_restore_plus) `webos25/kmod` at `e42c98eb`, then the HBR hooks
on top. `out/earc_route-4.4.ko` was built from that source and is the file tested on the C1; its SHA-256 is in
`out/earc_route-4.4.json`.

Building needs three private files from your own TV (`kernel.bin`, `/proc/kallsyms` as `kallsyms.txt`, and one stock
module as `stock-module.ko`; they are checked against, never embedded) and Docker:

```sh
sh build.sh /path/to/capture                       # writes out/earc_route-4.4.ko and out/earc_route-4.4.json
sh test/legacy-audio/run.sh /path/to/capture       # QEMU host test, 1 and 4 CPUs
```

## Licence

GPL-2.0-only (`LICENSE`, `NOTICE`). The module derives from Glasshouse's native-route and lg-g5-dts; see `NOTICE`.
Not affiliated with LG Electronics.
