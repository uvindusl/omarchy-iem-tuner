# Omarchy IEM Tuner

A parametric EQ tuner and interactive frequency response chart plugin (`uvindu.iem-tuner`) for the [Omarchy](https://omarchy.org) shell, powered by PipeWire's built-in `filter-chain` DSP.

## Features

- **Interactive Frequency Response Chart**: 20 Hz – 20 kHz logarithmic curve (-12 dB to +12 dB) with draggable band nodes.
- **8-Band Parametric EQ**: Live `Freq`, `Gain`, and `Q` control using PipeWire's `bq_lowshelf`, `bq_peaking`, and `bq_highshelf` filters.
- **IEM Target Presets**: `Flat`, `Harman IE`, `IEF Neutral`, `V-Shape`, `Vocal`, and `Bass Boost`.
- **Automatic Output Detection**: Detects connected USB DACs, adapters, and headphones via `pw-dump` and routes the EQ filter-chain directly to the selected sink.
- **Bar Controls**: Left-click to open the tuner popup; right-click to toggle EQ active/bypass.

## Install

```bash
omarchy plugin add https://github.com/uvindusl/omarchy-iem-tuner --enable
```

Or place it on the right section of the bar:

```bash
omarchy plugin enable uvindu.iem-tuner --section right
```

## Requirements

- Omarchy shell (`omarchy-shell`)
- PipeWire (`pw-dump`, `pw-cli`, `wpctl`, `filter-chain.service`)
- Python 3
