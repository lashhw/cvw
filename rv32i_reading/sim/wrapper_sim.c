// DPI-C stub required because src/generic/mem/rom1p1r.sv and ram1p1rwbe.sv
// import getenvval() under Verilator.
#include <stdlib.h>

#include "Vtb_rv32i__Dpi.h"

const char *getenvval(const char *name) {
    const char *val = getenv(name);
    return (val != NULL) ? val : "";
}
