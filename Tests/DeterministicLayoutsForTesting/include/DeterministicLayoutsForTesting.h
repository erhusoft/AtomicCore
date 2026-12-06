#ifndef DETERMINISTIC_LAYOUTS_FOR_TESTING_H
#define DETERMINISTIC_LAYOUTS_FOR_TESTING_H

/// 1 when this image's constructor ran and found `SAG_BACKGROUND_LAYOUTS` unset, so it set it to `0`; 0 when the variable was already set.
int sag_core_deterministic_layouts_for_testing(void);

#endif
