// Stub for service command DPI functions
`ifndef UVM_SVCMD_SVH
`define UVM_SVCMD_SVH

`ifndef UVM_CMDLINE_NO_DPI
  `define UVM_CMDLINE_NO_DPI
`endif

// Stub implementations without DPI and without unsupported chandle type
function automatic string uvm_dpi_get_next_arg(int init=0);
  return "";
endfunction

function automatic string uvm_dpi_get_tool_name();
  return "iverilog";
endfunction

function automatic string uvm_dpi_get_tool_version();
  return "12.0";
endfunction

// Use bit/int instead of unsupported chandle type
function automatic int uvm_dpi_regcomp(string regex);
  return 0;
endfunction

function automatic int uvm_dpi_regexec(int preg, string str);
  return 0;
endfunction

function automatic void uvm_dpi_regfree(int preg);
  // stub
endfunction

`endif
