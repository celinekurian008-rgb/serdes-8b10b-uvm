// Stub for HDL DPI functions

`ifndef UVM_HDL_SVH
`define UVM_HDL_SVH

`ifndef UVM_HDL_NO_DPI
  `define UVM_HDL_NO_DPI
`endif

// Stub implementations without DPI
function automatic int uvm_hdl_read_bit(string path, output bit value);
  return 0;
endfunction

function automatic int uvm_hdl_read_int(string path, output int value);
  return 0;
endfunction

function automatic int uvm_hdl_read_string(string path, output string value);
  return 0;
endfunction

function automatic int uvm_hdl_write_bit(string path, bit value);
  return 0;
endfunction

function automatic int uvm_hdl_write_int(string path, int value);
  return 0;
endfunction

function automatic int uvm_hdl_write_string(string path, string value);
  return 0;
endfunction

function automatic int uvm_hdl_check_path(string path);
  return 0;
endfunction

function automatic int uvm_hdl_force(string path, string value);
  return 0;
endfunction

function automatic int uvm_hdl_release(string path);
  return 0;
endfunction

`endif
