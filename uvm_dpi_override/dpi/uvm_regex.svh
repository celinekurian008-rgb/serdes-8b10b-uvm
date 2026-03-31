// Stub for regex DPI functions

`ifndef UVM_REGEX_SVH
`define UVM_REGEX_SVH

`ifndef UVM_REGEX_NO_DPI
  `define UVM_REGEX_NO_DPI
`endif

// Stub implementation
function automatic int uvm_re_match(string regex, string str);
  return 1;
endfunction

`endif
