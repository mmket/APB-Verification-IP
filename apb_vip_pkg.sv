`ifndef APB_VIP_PKG_SV
`define APB_VIP_PKG_SV

`timescale 1ns / 1ps

package apb_vip_pkg;
  import uvm_pkg::*;
  `include "uvm_macros.svh"

  typedef enum {APB_READ, APB_WRITE} apb_cmd_e;

  class apb_txn extends uvm_sequence_item;
    `uvm_object_utils_begin(apb_txn)
      `uvm_field_enum(apb_cmd_e, cmd, UVM_DEFAULT)
      `uvm_field_int(addr, UVM_DEFAULT)
      `uvm_field_int(wdata, UVM_DEFAULT)
      `uvm_field_int(rdata, UVM_DEFAULT)
      `uvm_field_int(slverr, UVM_DEFAULT)
    `uvm_object_utils_end

    rand apb_cmd_e   cmd;
    rand logic [31:0] addr;
    rand logic [31:0] wdata;
         logic [31:0] rdata;
         bit          slverr;

    function new(string name = "apb_txn");
      super.new(name);
    endfunction
  endclass

  typedef virtual apb_vip_if apb_vif_t;

  class apb_sequencer extends uvm_sequencer #(apb_txn);
    `uvm_component_utils(apb_sequencer)
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction
  endclass

  class apb_driver extends uvm_driver #(apb_txn);
    `uvm_component_utils(apb_driver)
    apb_vif_t vif;
    uvm_analysis_port #(apb_txn) sent_ap;

    function new(string name, uvm_component parent);
      super.new(name, parent);
      sent_ap = new("sent_ap", this);
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (!uvm_config_db#(apb_vif_t)::get(this, "", "vif", vif)) begin
        `uvm_fatal("APB_DRV", "No apb_vip_if via uvm_config_db::set(..., \"vif\", ...)")
      end
    endfunction

    task run_phase(uvm_phase phase);
      apb_txn tr;
      apb_txn tr_copy;
      vif.drive_idle();
      forever begin
        seq_item_port.get_next_item(tr);
        drive_transfer(tr);
        $cast(tr_copy, tr.clone());
        sent_ap.write(tr_copy);
        seq_item_port.item_done();
      end
    endtask

    task drive_transfer(ref apb_txn tr);
      @(posedge vif.pclk);
      vif.psel    <= 1'b1;
      vif.penable <= 1'b0;
      vif.pwrite  <= (tr.cmd == APB_WRITE);
      vif.paddr   <= tr.addr;
      vif.pwdata  <= tr.wdata;

      @(posedge vif.pclk);
      vif.penable <= 1'b1;

      do @(posedge vif.pclk);
      while (!vif.pready);

      if (tr.cmd == APB_READ) begin
        tr.rdata = vif.prdata;
      end
      tr.slverr = vif.pslverr;

      @(posedge vif.pclk);
      vif.drive_idle();
    endtask
  endclass

  class apb_monitor extends uvm_monitor;
    `uvm_component_utils(apb_monitor)
    apb_vif_t vif;
    uvm_analysis_port #(apb_txn) ap;

    function new(string name, uvm_component parent);
      super.new(name, parent);
      ap = new("ap", this);
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (!uvm_config_db#(apb_vif_t)::get(this, "", "vif", vif)) begin
        `uvm_fatal("APB_MON", "No apb_vip_if via uvm_config_db::set(..., \"vif\", ...)")
      end
    endfunction

    task run_phase(uvm_phase phase);
      apb_txn tr;
      forever @(posedge vif.pclk) begin
        if (vif.psel && vif.penable && vif.pready) begin
          tr = apb_txn::type_id::create("tr");
          tr.cmd    = vif.pwrite ? APB_WRITE : APB_READ;
          tr.addr   = vif.paddr;
          tr.wdata  = vif.pwdata;
          tr.rdata  = vif.prdata;
          tr.slverr = vif.pslverr;
          ap.write(tr);
        end
      end
    endtask
  endclass

  class apb_agent_cfg extends uvm_object;
    `uvm_object_utils(apb_agent_cfg)
    uvm_active_passive_enum is_active = UVM_ACTIVE;

    function new(string name = "apb_agent_cfg");
      super.new(name);
    endfunction
  endclass

  class apb_agent extends uvm_agent;
    `uvm_component_utils(apb_agent)
    apb_agent_cfg cfg;
    apb_sequencer sqr;
    apb_driver    drv;
    apb_monitor   mon;
    uvm_analysis_port #(apb_txn) ap;

    function new(string name, uvm_component parent);
      super.new(name, parent);
      ap = new("ap", this);
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (!uvm_config_db#(apb_agent_cfg)::get(this, "", "cfg", cfg)) begin
        cfg = apb_agent_cfg::type_id::create("cfg");
      end
      mon = apb_monitor::type_id::create("mon", this);
      if (cfg.is_active == UVM_ACTIVE) begin
        sqr = apb_sequencer::type_id::create("sqr", this);
        drv = apb_driver::type_id::create("drv", this);
      end
    endfunction

    function void connect_phase(uvm_phase phase);
      super.connect_phase(phase);
      mon.ap.connect(ap);
      if (cfg.is_active == UVM_ACTIVE) begin
        drv.seq_item_port.connect(sqr.seq_item_export);
      end
    endfunction
  endclass

  // Reusable base sequence for directed APB accesses.
  class apb_base_seq extends uvm_sequence #(apb_txn);
    `uvm_object_utils(apb_base_seq)
    function new(string name = "apb_base_seq");
      super.new(name);
    endfunction

    task apb_write(logic [31:0] addr, logic [31:0] data);
      apb_txn tr;
      tr = apb_txn::type_id::create("wr_tr");
      tr.cmd   = APB_WRITE;
      tr.addr  = addr;
      tr.wdata = data;
      start_item(tr);
      finish_item(tr);
    endtask

    task apb_read(logic [31:0] addr, output logic [31:0] data);
      apb_txn tr;
      tr = apb_txn::type_id::create("rd_tr");
      tr.cmd  = APB_READ;
      tr.addr = addr;
      start_item(tr);
      finish_item(tr);
      data = tr.rdata;
    endtask
  endclass

endpackage

`endif
