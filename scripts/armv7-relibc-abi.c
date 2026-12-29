/* Compile-time contract between ARMv7 GCC and Relibc's public C headers.
 * This include order mirrors OpenLibm's s_nan.c, which exposed the missing
 * size_t declaration before Relibc's library build could finish.
 */
#define _GNU_SOURCE 1

/* Keep string.h first: it must provide size_t without another header masking it. */
#include <string.h>
#include <stddef.h>
#include <sys/types.h>
#include <sys/stat.h>
#include <stdint.h>
#include <inttypes.h>
#include <sys/timeb.h>
#include <err.h>
#include <ctype.h>
#include <float.h>
#include <openlibm_math.h>

_Static_assert(sizeof(void *) == 4, "ARMv7 Redox requires 32-bit pointers");
_Static_assert(sizeof(uint32_t) == 4, "uint32_t width mismatch");
_Static_assert(sizeof(struct timeb) >= sizeof(time_t), "timeb must expose time_t");
_Static_assert(sizeof(long) == 4, "ARMv7 Redox requires 32-bit long");
_Static_assert(sizeof(size_t) == sizeof(void *), "size_t width mismatch");
_Static_assert(__builtin_types_compatible_p(size_t, __SIZE_TYPE__),
               "Relibc size_t must match GCC __SIZE_TYPE__");
_Static_assert(__builtin_types_compatible_p(ptrdiff_t, __PTRDIFF_TYPE__),
               "Relibc ptrdiff_t must match GCC __PTRDIFF_TYPE__");
_Static_assert(__builtin_types_compatible_p(intptr_t, __INTPTR_TYPE__),
               "Relibc intptr_t must match GCC __INTPTR_TYPE__");
_Static_assert(__builtin_types_compatible_p(uintptr_t, __UINTPTR_TYPE__),
               "Relibc uintptr_t must match GCC __UINTPTR_TYPE__");
_Static_assert(sizeof(ssize_t) == sizeof(size_t), "ssize_t width mismatch");
_Static_assert(sizeof(off_t) == 8, "ARMv7 off_t must be 64-bit");
_Static_assert(sizeof(time_t) == 8, "ARMv7 time_t must be 64-bit");
_Static_assert(sizeof(ino_t) == 8, "ARMv7 ino_t must be 64-bit");
_Static_assert(sizeof(dev_t) == 8, "ARMv7 dev_t must be 64-bit");
_Static_assert(sizeof(nlink_t) == 4, "ARMv7 nlink_t follows 32-bit unsigned long");
_Static_assert(sizeof(blksize_t) == 4, "ARMv7 blksize_t follows 32-bit long");
_Static_assert(sizeof(blkcnt_t) == 8, "ARMv7 blkcnt_t must be 64-bit");
_Static_assert((ssize_t)-1 < 0, "ssize_t must be signed");
_Static_assert(sizeof(double) == 8, "AAPCS32 double must be binary64");
_Static_assert(sizeof(long double) == sizeof(double),
               "AAPCS32 long double must use binary64");

static void (*const armv7_err_set_file_api)(FILE *) = err_set_file;
static const char *const armv7_uint32_format = "%" PRIu32;

/* Keep all declaration probes live under -Wall -Wextra -Werror. */
int armv7_relibc_abi_contract(void) {
    if (armv7_err_set_file_api == 0 || armv7_uint32_format == 0) {
        return -1;
    }
    return (int)sizeof(struct timeb);
}
