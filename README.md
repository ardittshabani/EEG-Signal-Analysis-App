# EEG Signal Analysis App

An interactive MATLAB GUI for exploring multichannel EEG recordings: filtering, spectral analysis, EEG band decomposition and real-time playback.

## Requirements

- MATLAB R2020b or later
- Signal Processing Toolbox (`butter`, `filtfilt`, `pwelch`)

## Quick start

```matlab
eeg_visualizer
```

Click **Load CSV...** and choose a file (the repo includes `s00.csv`, 19 channels, 31,000 samples, no header).

> **Set the sampling rate first.** The default is 256 Hz. If your recording uses a different rate, enter it in the *Sampling rate* field, otherwise frequency axes and band filters will be wrong.

## Input format

- Plain CSV/text, one row per sample, one column per channel (a channels × samples file is detected and transposed automatically).
- Header rows, empty columns and incomplete rows are skipped.
- If the first column is time in seconds, tick **First column is time (s)** before loading; the sampling rate is then derived from it.

## Features

| Area | What you get |
|------|--------------|
| Signals | Raw and filtered traces for the selected channel |
| Filtering | 4th-order Butterworth band-pass (editable low/high cutoffs), optional 50/60 Hz notch, DC offset removal |
| Spectrum | Welch power spectral density (dB) of the current window |
| Band power | Relative power in Delta (0.5-4 Hz), Theta (4-8), Alpha (8-13), Beta (13-30), Gamma (30-50) |
| EEG Bands tab | Each band's filtered time series |
| Navigation | Window-length field and position slider |
| Playback | Real-time playback at 0.25x-4x |
| Export | Filtered channel to CSV; plots to PNG |

All filters are zero-phase (`filtfilt`) and use second-order sections for numerical stability. Filtering is computed once per channel/setting change, so scrubbing and playback stay responsive.

## Notes

- Band edges above the Nyquist frequency (fs/2) are skipped or clamped.
- Invalid filter settings (e.g. low cutoff >= high cutoff) show a warning and that filter is skipped.

## Files

- `eeg_visualizer.m` - the application (single file)
- `s00.csv` - sample 19-channel recording

## Browser version

`web/index.html` is a dependency-free JavaScript port (same filters, Welch PSD, band power, scrubbing and playback). Serve the repo root (e.g. `python3 -m http.server`) and open `/web/index.html`, or use **Load sample** after copying `s00.csv` next to it. Any CSV can also be loaded with the file picker.
