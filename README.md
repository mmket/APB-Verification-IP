# APB VIP (Project_e)

This folder provides a minimal reusable APB UVM VIP.

## Files

- `apb_vip_if.sv`: APB interface (`psel/penable/pwrite/paddr/pwdata/prdata/pready/pslverr`)
- `apb_vip_pkg.sv`: `apb_txn`, `apb_driver`, `apb_monitor`, `apb_sequencer`, `apb_agent`, `apb_base_seq`
- `compile_apb_vip.f`: simple file list for compilation

## How to use

1. Connect `apb_vip_if` to DUT APB port in your TB top.
2. Import package:
   - `import uvm_pkg::*;`
   - `import apb_vip_pkg::*;`
3. Set vif:
   - `uvm_config_db#(apb_vif_t)::set(null, "uvm_test_top.env.apb.*", "vif", apb_if_inst);`
4. (Optional) Set active/passive config with `apb_agent_cfg`.
5. Start a sequence on `apb_sequencer`, or derive from `apb_base_seq`.

## Notes

- Default transaction fields are 32-bit address/data.
- Agent supports `UVM_ACTIVE` and `UVM_PASSIVE`.
