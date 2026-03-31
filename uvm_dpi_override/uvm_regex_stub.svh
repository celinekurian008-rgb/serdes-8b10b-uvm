// Stub for regex DPI functions
`ifndef UVM_REGEX_SVH
`define UVM_REGEX_SVH

`ifndef UVM_REGEX_NO_DPI
  `define UVM_REGEX_NO_DPI
`endif

// Stub implementation using bit instead of chandle
function automatic int uvm_re_match(string regex, string str);
  return 1;  // Always match for now
endfunction

`endif
