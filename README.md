# surface-dgpu

Power the discrete GPU (NVIDIA GM108M / GeForce 940M) in a first-generation
Surface Book on and off from the Omarchy status bar.

## Why this exists

The Surface Book 1 puts the dGPU in the keyboard base, and the firmware leaves
it **powered off** until its ACPI power resource (root port `\_SB.PCI0.RP05`) is
turned on. Linux then sees no NVIDIA device at all — `lspci` shows only the
Intel HD 520.

The board has **no MUX**: the desktop stays on the Intel iGPU, and the dGPU is
used per app through PRIME render offload (`prime-run`). The GPU only exists
while the keyboard base is attached.

This project has two parts:

- **`bin/surface-dgpu`** — turns the GPU on and off using `acpi_call` plus a raw
  I2C write, and rescans the PCI bus. It reports `on`, `off`, or `detached`.
- **`plugin/`** — an Omarchy bar widget (microchip icon) that shows the state
  and toggles the GPU on left click.

## How the firmware switch works

`HGON`/`HGOF` on `\_SB.PCI0.RP05` implement the power-up/down sequences. Both
send a command to the Surface Aggregator (SAM, `MSHW0030` on I2C0, address
`0x28`) through `SCMD`. The firmware writes it via a `GenericSerialBus` OpRegion
with `AttribRawBytes(0x1A)`, which **mainline `i2c-core-acpi` does not support**
(it returns `AE_BAD_PARAMETER`), so the in-kernel write always fails.

The helper works around that on the stock kernel:

1. It sends the exact same 27-byte SAM payload over raw I2C itself, with
   `tools/i2craw.c` (`I2C_SLAVE_FORCE`, because `hid-sensor-hub` already owns
   address `0x28`).
2. It calls `HGON`/`HGOF` with `SSBR=0` (via `\_SB.PCI0.I2C0._REG 0x9 0x0`) so
   the firmware's own `SCMD` is a no-op instead of failing.

### Re-on caveat (why `off` does not retrain the link)

`HGOF` ends with `LDIS`/`RLNK` (link disable + retrain). If that runs while the
GPU is already unpowered, the root port's LTSSM latches a link-training error
(`Link Status` bit 11) and **no later `HGON` can recover it until reboot**.

So `off` sends the SAM power-off command first, then calls `HGOF` with
`SSBR=1`. Its `SCMD` fails, which aborts the method *before* the bad retrain;
by then the link-down, power-GPIO and reset-assert steps have already run and
`GLNK` has been cleared, so a later `HGON` still executes.

If the link does latch an error, the bar keeps working but the GPU cannot come
back until a reboot. `sudo surface-dgpu probe` prints the link status and flags
this case.

## Requirements

- Omarchy/Arch on the stock `linux-omarchy` kernel (no linux-surface kernel)
- `acpi_call-dkms` — built for `linux-omarchy`; its headers are already installed
- `pciutils` — for `setpci` diagnostics
- `base-devel` — `cc` builds the tiny `i2craw` helper
- `i2c-dev` module (loaded automatically by the installer)
- For actual GPU use: `nvidia-580xx-dkms`, `nvidia-580xx-utils`, `nvidia-prime`
  (`580` is the last NVIDIA branch that supports Maxwell)

## Install

```bash
sudo pacman -S --needed acpi_call-dkms pciutils base-devel
./install.sh --with-driver      # omit --with-driver to skip the NVIDIA packages
```

`install.sh` builds and installs `i2craw` to
`/usr/local/lib/surface-dgpu/i2craw`, installs the helper to
`/usr/local/bin/surface-dgpu`, adds a passwordless sudo rule **scoped to that
one helper**, links the plugin into `~/.config/omarchy/plugins/`, and enables
the widget in the bar.

Then power the GPU on once and check the driver:

```bash
sudo surface-dgpu on
nvidia-smi
```

## Use

- **Left-click** the microchip icon to toggle the GPU.
- The icon is bright when the GPU is on, dim when off, and dim/unavailable
  when the base is detached.
- Send an app to the dGPU:

  ```bash
  prime-run <app>
  # or set the environment yourself:
  __NV_PRIME_RENDER_OFFLOAD=1 __GLX_VENDOR_LIBRARY_NAME=nvidia <app>
  ```

## Safety

- **Turn the GPU off before detaching the screen.** Use the icon or
  `sudo surface-dgpu off`.
- The firmware powers the GPU off on every boot, so it starts `off`.
- Do not power off by hand outside the helper: `HGOF`'s final retrain while the
  GPU is unpowered wedges the root port until reboot (see the caveat above).
- "NVIDIA GPU has fallen off the bus" is a known Surface Book 1 failure mode.
  Power off before detaching, and reboot if it happens.
- Expect extra battery drain while on. A 940M is only somewhat faster than the
  HD 520 — this is most useful for CUDA/OpenCL or one specific app.

## Commands

```bash
surface-dgpu status    # on | off | detached   (no root)
surface-dgpu on        # needs root
surface-dgpu off       # needs root
surface-dgpu toggle    # needs root
surface-dgpu probe     # needs root; diagnostics (GGIV, SAM bus, link status)
```

## Troubleshooting

- GPU does not appear: `sudo surface-dgpu on`, then `lspci -nn | grep 10de`.
- `probe` shows `!! link training error latched`: the root port is wedged;
  **reboot**. This is the failure mode the `off` path is designed to avoid.
- Rail never comes up (`GGIV != 1`): check that the base is attached and that
  the SAM address is reachable:
  `ls /sys/bus/i2c/devices/i2c-MSHW0030:*` and `dmesg | grep -i i2c`.
- `SCMD`/`HGON` errors on stderr are expected while `SSBR=1`; the helper only
  uses that state to force `HGOF` to abort before its retrain.
- Driver: `lsmod | grep nvidia` and `nvidia-smi`.
- After a kernel update, DKMS should rebuild via the pacman hook; if not,
  `sudo dkms autoinstall`.
- Logs: `dmesg | grep -iE 'nvidia|nouveau|pcie'`.
- Inspect the firmware with `sudo ./tools/dump-acpi.sh` if you want to see the
  exact `HGON`/`HGOF`/`SCMD` methods.

## Uninstall

```bash
sudo surface-dgpu off   # if currently on
./uninstall.sh
```

Removes the widget, helper, `i2craw`, and sudo rule. Installed NVIDIA packages
are left in place.

## Credits

The ACPI power method and the `MSHW0041`/`surface dgpu` background come from the
[linux-surface](https://github.com/linux-surface/linux-surface) project and its
Surface Book wiki.
