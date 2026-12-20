# Anime4K

The shaders here are taken verbatim from [bloc97/Anime4K](https://github.com/bloc97/Anime4K),
under the MIT licence in `LICENSE`. The M and L files come from commit
`7684e9586f8dcc738af08a1cdceb024cc184f426`; the two S files are identical to that
commit as well. They are not edited by hand and should not be: they are weights.

* `Anime4K_Restore_CNN_S.glsl` — four convolution passes with a residual
  connection, trained to undo the blur and compression a low-bitrate encode
  leaves behind.
* `Anime4K_Upscale_CNN_x2_S.glsl` — four convolutions and a depth-to-space pass
  that doubles the picture.

* `*_M.glsl` and `*_L.glsl` — the same two jobs with larger networks, offered
  as the «Средний» and «Максимум» presets.

`S` is the small variant. How many frames a second each one manages has to be read
off the player's own counter on the device in hand. The repository also ships VL,
UL and GAN variants, which are sized for a desktop GPU and are not included.

`Tools/convert-anime4k.py` translates them into Core Image Metal kernels, since
the originals are written for mpv's shader hook format. Run it again after
updating the files here — never edit the generated output.
