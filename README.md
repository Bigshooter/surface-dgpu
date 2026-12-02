# surface-dgpu

Power the discrete GPU (NVIDIA GM108M / GeForce 940M) in a first-generation
Surface Book on and off from the Omarchy status bar.

## Why this exists

The Surface Book 1 puts the dGPU in the keyboard base, and the firmware leaves
it **powered off** until something flips an ACPI switch. Linux then sees no
NVIDIA device at all — `lspci` shows only the Intel HD 520 — and no driver
alone can fix that.

This project has two parts:

- **`bin/surface-dgpu`** — flips the GPU through the ACPI method on
  `\_SB.PCI0.RP05` (using `acpi_call`) and rescans the PCI bus. It reports
  `on`, `off`, or `detached`.
- **`plugin/`** — an Omarchy bar widget (microchip icon). It shows the current
  state and toggles the GPU on left click.

The board has **no MUX**: the desktop stays on the Intel iGPU, and the dGPU is
used per app through PRIME render offload (`prime-run`). The GPU only exists
while the keyboard base is attached.

## Requirements

- Omarchy/Arch on the stock `linux-omarchy` kernel (no linux-surface needed)
- `acpi_call-dkms` — built for `linux-omarchy`; its headers are already installed
- `pciutils` — for PCI inspection
- For actual GPU use: `nvidia-580xx-dkms`, `nvidia-580xx-utils`, `nvidia-prime`
  (`580` is the last NVIDIA branch that supports Maxwell)

## Install

```bash
sudo pacman -S --needed acpi_call-dkms pciutils
./install.sh --with-driver      # omit --with-driver to skip the NVIDIA packages
```

`install.sh` installs the helper to `/usr/local/bin/surface-dgpu`, adds a
passwordless sudo rule **scoped to that one helper**, links the plugin into
`~/.config/omarchy/plugins/`, and enables the widget in the bar.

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
surface-dgpu probe     # needs root; diagnostics for ACPI failures
```

## Troubleshooting

- GPU does not appear: `sudo surface-dgpu on`, then `lspci -nn | grep 10de`.
- `HGON` returns **`AE_BAD_PARAMETER`** and the GPU stays absent: run
  `sudo surface-dgpu probe`. It tries several call forms and prints each ACPI
  reply. A zero-argument `HGON` that fails with a non-AML error means the ACPI
  method runs but cannot reach the embedded controller — the Surface Aggregator
  (SAM) handshake is not set up. On the stock `linux-omarchy` kernel the
  `MSHW0041:00` dGPU device shows `waiting_for_supplier` and the `surface_dgpu`
  driver (which performs the SAM handshake) is not present; that support lives
  in the linux-surface patch set. Inspect the firmware with
  `sudo ./tools/dump-acpi.sh` if you want to see exactly what `HGON` calls.
- Driver: `lsmod | grep nvidia` and `nvidia-smi`.
- After a kernel update, DKMS should rebuild via the pacman hook; if not,
  `sudo dkms autoinstall`.
- Logs: `dmesg | grep -iE 'nvidia|nouveau|pcie'`.

## Uninstall

```bash
sudo surface-dgpu off   # if currently on
./uninstall.sh
```

Removes the widget, helper, and sudo rule. Installed NVIDIA packages are left
in place.

## Credits

The ACPI power method and the `MSHW0041`/`surface dgpu` background come from the
[linux-surface](https://github.com/linux-surface/linux-surface) project and its
Surface Book wiki.
