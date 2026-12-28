/* Compile-time contract between the ARMv7 GCC builtins and Relibc headers.
 * The include order mirrors GCC's libgcc tsystem.h: GCC stddef first, then
 * the target sys/types header. This catches incompatible typedefs before
 * all-target-libgcc spends time compiling.
 */
#define _GNU_SOURCE 1
#include <stddef.h>
#include <sys/types.h>
#include <stdint.h>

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
