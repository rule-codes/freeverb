# freeverb

Use this package when a sampled sound needs a room around it. `Freeverb` is Jezar's public-domain reverberator: the channels summed, eight damped comb filters in parallel and four all-pass filters in series, once for each side. `reverberation(of:)` gives the wet sound alone, two channels as long as the input, to mix under the dry sound at whatever level the caller chooses.

## Laws

- The delays are Freeverb's own at 44.1 kHz, scaled to the signal's rate; the right side's are `spread` ticks longer, so with a spread of zero both sides are the same.
- Each comb feeds back 0.7 + 0.28 × `room` and low-passes its feedback by 0.4 × `damping`; the all-passes reflect 0.5; the input is scaled by 0.015. The defaults, room and damping 0.5 and spread 23, are Freeverb's.
- Every filter starts from rest. Silence gives silence, and nothing sounds before the shortest path through the filters.
- The result is as long as the input: a tail that would ring past its end is cut, and a caller who wants it pads the input first.
- `roomed(_:share:)` takes a sound of two channels, sends the mean of the two through the reverberator, scales the wet sound so its left side's root mean square is `share` times the mean's, and adds it to the sound. A sound of any other number of channels fails with `.channels`.
