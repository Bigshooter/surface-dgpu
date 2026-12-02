# Post-reboot test (ON -> OFF -> ON)

Run after a fresh boot. The firmware starts with the dGPU off.

```bash
cd ~/Work/surface-dgpu

# 1. Cold ON
surface-dgpu status                 # expect: off
sudo surface-dgpu on                # expect: HGON -> 0x0 (<300 ms), then "on"
lspci -nn | grep 10de               # expect: 01:00.0 ... [10de:134b]
nvidia-smi --query-gpu=name,memory.total --format=csv,noheader

# 2. OFF (must NOT wedge the port)
sudo surface-dgpu off               # expect: HGOF -> AE_... (aborts at SCMD), "off"
surface-dgpu probe                  # expect: GGIV: 0x0, link status NOT 0x...8xx

# 3. Re-ON (this is the step that used to fail)
sudo surface-dgpu on                # expect: "on"
nvidia-smi --query-gpu=name --format=csv,noheader   # expect: GeForce 940M
```

If `probe` reports `link training error latched`, the OFF path retrained the
link while the GPU was unpowered; capture `dmesg | tail -40` before rebooting.
