FFmpeg (bundled, used to turn recorded clips into MP4 files)

This folder holds an unmodified FFmpeg build. {{GAME}} starts it as a separate program (ffmpeg) and never links it.
Version:  FFmpeg n8.1.4-43-gfc652537fd-20261221
Build:    BtbN FFmpeg-Builds, "lgpl" variant (configured with --enable-version3, WITHOUT --enable-gpl and WITHOUT --enable-nonfree),
          file ffmpeg-n8.1-latest-{{PLATFORM}}-lgpl-8.1 from https://github.com/BtbN/FFmpeg-Builds/releases/tag/latest
          (build scripts: https://github.com/BtbN/FFmpeg-Builds)
Source:   https://github.com/FFmpeg/FFmpeg/commit/fc652537fd  (also https://ffmpeg.org/download.html)
Licence:  GNU Lesser General Public License v3 or later, text in LICENSE.txt. FFmpeg is a trademark of Fabrice Bellard.
Encoders used: h264_mf (H.264 through Windows Media Foundation), libopenh264 (H.264), libvpx-vp9 (WebM), aac, libopus.
You may replace ffmpeg(.exe) in this folder with another build of your own; the game only calls it as a command line program.
