#include "DeterministicLayoutsForTesting.h"
#include <stdlib.h>

static int installed = 0;

// The engine builds comparison layouts on a background queue by default, as native does, so when they are published depends on time.
// The tests pin the engine's deterministic model (a layout is published right after its miss) by setting `SAG_BACKGROUND_LAYOUTS=0` when
// the test binary loads, before anything reads it; a variable set by whoever runs the tests is kept.
__attribute__((constructor)) static void keep_core_layouts_deterministic(void) {
    if (getenv("SAG_BACKGROUND_LAYOUTS") == NULL) {
#if defined(_WIN32)
        _putenv_s("SAG_BACKGROUND_LAYOUTS", "0");
#else
        setenv("SAG_BACKGROUND_LAYOUTS", "0", 0);
#endif
        installed = 1;
    }
}

int sag_core_deterministic_layouts_for_testing(void) { return installed; }
