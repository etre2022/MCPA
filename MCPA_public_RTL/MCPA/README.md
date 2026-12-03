# MCPA

RTL companion to *A Low-Overhead Memory-to-Compute Soft-Error Protection Architecture With Error-Space Validation and Significance-Aware Redundancy for Spaceborne AI Accelerators*.

- **SEAL:** BaseECC72 encoder and decoder with an 8-bit certificate for each 64-bit data word. The read guard admits data only after ECC acceptance and certificate validation.
- **DPAM:** signed INT8 approximate multiplier with exponent ATMR, majority voting, mantissa fault detection, and redundant-result substitution.
- **NVDLA:** NVDLA-derived INT8 compute slice integrating protected activation and weight buffers, operand recovery control, and 2,048 DPAM lanes. `mcpa_nvdla_top` is the integration top.

## Build

From the repository root, compile each design in a fresh ModelSim/Questa work library using its file list (`seal.f`, `dpam.f`, or `nvdla.f`):

```sh
vlib work
vlog -sv -f nvdla.f
```

## Integration

Load each 1,024-bit CBUF payload (two 512-bit rows) least-significant byte first through `load_valid` and `load_ready`. Start a tile when `start_ready` is high, with `data_addr` identifying the activation row and `weight_base` identifying the first of 16 consecutive weight rows. Set `scenario=0` for normal operation. After successful completion (`done` with `failed=0`), `result_index` selects a pair of signed 22-bit partial sums.

The recovery controller requires an external trusted data source. In response to `source_req`, return the requested bank, address and transaction ID, together with `response_word`, `source_valid` and `source_integrity_ok`. Respond within the 16-cycle recovery wait and discard pending responses on reset. The controller revalidates refilled operands before computation. The generic synchronous memory RTL can be mapped to a target memory with matching port semantics. Preserve the DPAM protection submodule boundaries and independent redundant logic during synthesis; verify protection in the mapped netlist.

## Fault injection

With Python 3.9+ and ModelSim on PATH, run from the repository root:

```sh
python Fault_Injection/run.py
```

The SEAL testbench injects codeword and certificate faults, including a certificate-collision case. The DPAM testbench verifies detector-driven substitution and restoration of the primary path. Expected output:

```text
SEAL_FI_PASS cases=6
DPAM_FI_PASS substitutions=3
```

## Scope and license

This repository contains the core design RTL, component-level fault-injection testbenches, and compilation instructions. The integration uses an independent operand scheduler; it is not the full native NVDLA pipeline. This is a functional RTL release, not the original technology-specific implementation project used to obtain the reported PPA. Platform-specific implementation projects, full statistical fault-injection and inference evaluation frameworks, experimental data, and technology-dependent libraries are not included.

The design references the [NVIDIA NVDLA hardware project](https://github.com/nvdla/hw). The [NVIDIA Open NVDLA License and Agreement v1.0](LICENSE-NVDLA) is retained for applicable NVDLA-derived material. Rights in the original MCPA RTL and test code remain with the respective copyright holders; no additional license for that material is granted by this archive.
