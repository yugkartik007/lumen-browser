## [Bug]: Browser burns CPU 24/7 even when completely idle (event loop + chrome poller never sleep)

### Summary

A fully-loaded Lumen browser window, with **zero user input for minutes**, keeps waking the CPU continuously and consumes measurable CPU time forever. The main process and one WebKitWebProcess never reach 0% CPU. This drains battery on laptops and burns cloud/free-tier CPU on desktops, around the clock.

### Evidence (measured, Codespace 2-core container, `--local-fixtures --react-native`)

Browser launched and left strictly idle (no mouse, no keyboard, no navigation, no animations in page):

```
### PART 1: live top while nothing is happening
PID   COMMAND            %CPU
4724  lumen-browser      ~1.0-1.5   (never 0)
4817  WebKitWebProcess   ~10.0      (never 0)

### PART 2: strict 30-second idle window, CPU-tick audit (100 ticks = 1s of one core)
lumen-browser main  : +25 ticks = 0.83% of one core, forever
WebKitWebProcess 4817: kept consuming ticks (visible at 10% in top)
```

Per-process audit of the full tree (`probe3`): every `bwrap` and `WebKitNetworkProcess` child reads **0 ticks** over the window; only the main process and the renderer compositing process keep burning. A healthy idle browser reports ~0.

- Video proof: see attached recording (`lumen-idle-cpu-proof.mp4` / GIF below) — a terminal running `top` next to the idle browser: the numbers never drop to 0.
- Reproduction scripts: `recordings/idle-cpu-probe.sh`, `probe3.sh`, full output log in this branch under `recordings/`.

### Root cause (code review, `main` @ `fbd7021`)

Two unconditional wake sources:

1. **Main event loop never sleeps** — `src/lifecycle.rs:376-378`:
```rust
event_loop.run(move |event, _, control_flow| {
    *control_flow =
        ControlFlow::WaitUntil(std::time::Instant::now() + Duration::from_millis(50));
```
This forces tao/GTK to wake **20 times per second for the entire lifetime of the process**, even when there is nothing to do (no pending animation, no loading, no timers). `ControlFlow::Wait` is the correct default; `WaitUntil` should only be set when something actually needs a timed wakeup.

2. **React chrome poller runs forever** — `src/react_chrome.rs:485`:
```rust
gtk::glib::timeout_add_local(Duration::from_millis(16), move || { ... })
```
A 60 Hz poll loop that reads the pointer position and recomputes hover/reveal state **every 16 ms forever**, even when the window is unfocused, the pointer is outside, and nothing is animating. The reveal/hide logic it serves only needs to run while a transition or hover state is actually in flight.

Together: the 60 Hz poller keeps GTK timers pending, and `WaitUntil(now+50ms)` keeps the event loop spinning, so the process never reaches an idle state where the OS could keep the core parked.

### Justification (why this is the biggest bug in the repo)

- Affects **every user, every session, all the time** — not an edge case.
- It is the definition of a browser anti-feature: a browser's #1 job after rendering is to *get out of the way*; Chrome/Firefox/WebKit ship idle-gating precisely for battery life.
- Directly measurable (tick deltas above), not speculative.
- Secondary effect: the busy event loop starves smooth rendering on weak hardware (the same reason the app can feel sluggish under load).

### Reproduce

1. Build and launch: `./target/release/lumen-browser --local-fixtures --react-native`
2. Do nothing for ~1 minute (no mouse over the window, no input).
3. `top -p $(pgrep -x lumen-browser)` → CPU% never reaches 0.
4. Strict proof — measure ticks over a quiet 30 s window:
   ```bash
   BPID=$(pgrep -x lumen-browser | head -1)
   T0=$(awk '{print $14+$15}' /proc/$BPID/stat); sleep 30
   T1=$(awk '{print $14+$15}' /proc/$BPID/stat)
   echo "burned $((T1-T0)) CPU ticks while idle (healthy = ~0)"
   ```

### Suggested fix

1. `src/lifecycle.rs`: default to `ControlFlow::Wait`; only request `WaitUntil` when a timed cleanup (e.g. private-profile teardown) or animation is pending.
2. `src/react_chrome.rs`: gate the 16 ms poller — install it on demand (pointer enter/leave, reveal state change, animation frames) and `return ControlFlow::Break` once the chrome is quiescent for ~200 ms (nothing hovered, no animation, no popup). The hover bands can be recomputed from GTK enter/leave/motion events instead of a fixed-rate poll.
