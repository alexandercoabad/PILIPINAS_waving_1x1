<!---

This file is used to generate your project datasheet. Please fill in the information below and delete any unused
sections.

You can also include images in this folder and reference them in the markdown. Each image must be less than
512 kb in size, and the combined size of all images must be less than 1 MB.
-->

## How it works

A 128 x 64 pixel Philippine flag bounces around a 640 x 480 VGA screen like a DVD screensaver while it waves, and
"PILIPINAS" is spelled out on 7-segment digits at the bottom.

* **No bitmap.** The flag is drawn by geometry: the blue and red fields, the white triangle, the gold sun (a round disc with
  eight rays) and the three stars. This replaced a 128 x 64 ROM and is what lets the design fit one tile.
* **Wave.** The flag is cut into columns of 2 pixels. Each column is moved up or down by a sine of up to 6 pixels that travels
  to the right (one column per frame), in single-pixel steps. The cloth is flat at the hoist and the amplitude grows by one
  pixel every 16 pixels from x = 32, so the sun stays undistorted and neighbouring columns never differ by more than 1 pixel.
* **Bounce.** Once per frame the flag moves one pixel horizontally and one vertically and reverses at the edges of the
  screen (and above the text).
* **Text.** Nine cells of 64 x 96 pixels, starting at x = 32 and y = 384. The letters P, I, L, I, P, I, N, A, S light up one at
  a time (8 frames each) and then the whole word is shown for a while before it starts again.
* **Pipeline.** Three registered stages keep every path short (the design is checked at 50 MHz although the pixel clock is
  25 MHz); the syncs are delayed to match.

## How to test

Connect a TinyVGA Pmod to `uo_out` (R1 G1 B1 VS R0 G0 B0 HS) and give the design a 25.175 MHz clock. There are no inputs.
`make -C test` runs a short cocotb test: sync timing, the flag colours and the one-pixel-per-frame bounce.

## External hardware

TinyVGA Pmod (or any resistor-DAC VGA connector with the same pinout).
