#include <stdlib.h>

#include "Vtb_cosim__Dpi.h"

const char *getenvval(const char *pszName) {
    const char *pszValue = getenv(pszName);
    return (pszValue != NULL) ? pszValue : "";
}
