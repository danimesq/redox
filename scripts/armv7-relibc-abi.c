/* Compile-time contract between ARMv7 GCC and Relibc's public C headers.
 * This include order mirrors OpenLibm's s_nan.c, which exposed the missing
 * size_t declaration before Relibc's library build could finish.
 */
#define _GNU_SOURCE 1
#include <ctype.h>
#include <float.h>
#include <openlibm_math.h>
#include <stdint.h>
#include <string.h>
#include <stddef.h>
#include <sys/types.h>

_Static_assert(sizeof(void *) == 4, "ARMv7 Redox requires 32-bit pointers");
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
_Static_assert((ssize_t)-1 < 0, "ssize_t must be signed");
_Static_assert(sizeof(double) == 8, "AAPCS32 double must be binary64");
_Static_assert(sizeof(long double) == sizeof(double),
               "AAPCS32 long double must use binary64");
