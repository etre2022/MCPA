# MCPA

RTL implementation accompanying the paper *A Low-Overhead Memory-to-Compute Soft-Error Protection Architecture With Error-Space Validation and Significance-Aware Redundancy for Spaceborne AI Accelerators*.

## RTL Design

- **SEAL:** ECC encoding, decoding, certificate generation, and post-ECC validation for 64-bit data words.
- **DPAM:** Signed INT8 approximate multiplier with exponent ATMR, mantissa fault detection, and redundant-result substitution.
- **NVDLA:** NVDLA-derived INT8 compute slice integrating SEAL-protected operand buffers, independent recovery control, and 2,048 DPAM multipliers.

## Compilation

From the repository root, compile the corresponding RTL in a fresh ModelSim/Questa work library using the provided file lists:

```sh
vlib work
vlog -sv -f nvdla.f
```

Use `seal.f` or `dpam.f` for standalone compilation of SEAL or DPAM, respectively.

## Integration

The integration top module is `mcpa_nvdla_top`.

Load activation and weight data through the `load_valid` and `load_ready` interface. Configure `data_addr` and `weight_base`, set `scenario=0`, and initiate computation when `start_ready` is asserted. Upon successful completion, use `result_index` to access the computed partial sums.

For operand recovery, connect the trusted data source to the `source_req` and response interfaces. Return the requested data with the corresponding bank, address, transaction ID, and integrity indication within 16 cycles. Discard pending responses on reset.

During synthesis, preserve the independent DPAM protection paths and verify their retention in the mapped netlist.

## Fault Injection

With Python 3.9+ and ModelSim on PATH, run the SEAL and DPAM fault-injection testbenches from the repository root:

```sh
python Fault_Injection/run.py
```

The testbenches verify ECC correction, certificate validation, fault detection, and redundant-result substitution.

Expected output:

```text
SEAL_FI_PASS cases=6
DPAM_FI_PASS substitutions=3
```

## License

The design references the [NVIDIA NVDLA hardware project](https://github.com/nvdla/hw). Applicable NVDLA-derived material is distributed under the [NVIDIA Open NVDLA License and Agreement v1.0](LICENSE-NVDLA). All rights in the original MCPA RTL and test code are reserved by their respective copyright holders.
