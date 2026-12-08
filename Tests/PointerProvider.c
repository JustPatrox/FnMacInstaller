#include <stdint.h>
#ifdef FNMAC_READ_ONLY_PROVIDER
const uint8_t isMouseLocked=0;
const uint8_t isPopupVisible=0;
#else
uint8_t isMouseLocked=0;
uint8_t isPopupVisible=0;
#endif
