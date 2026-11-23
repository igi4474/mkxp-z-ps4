#!/usr/bin/env bash
# Small, ABI-neutral fixes to headers of the toolchain built by easyrpg-ps4. Idempotent.
set -euo pipefail
OO="${OPENORBIS:-/opt/pacbrew/ps4/openorbis}"
# signal.h: the sa_sigaction macro names a union member that doesn't exist (__sa_sigaction is the real name).
sed -i 's/^#define sa_sigaction __sa_handler\.sa_sigaction$/#define sa_sigaction __sa_handler.__sa_sigaction/' "$OO/include/signal.h"
# pthread_np.h: FreeBSD's non-portable pthread API. libkernel exports these (FreeBSD ABI); only the
# ones with plain types are declared. Without the header, code built for __FreeBSD__ (Ruby) fails.
cat > "$OO/include/pthread_np.h" <<'EOH'
/* PS4: FreeBSD <pthread_np.h> subset; all functions are exported by libkernel. */
#ifndef _PS4_PTHREAD_NP_H
#define _PS4_PTHREAD_NP_H
#include <pthread.h>
#ifdef __cplusplus
extern "C" {
#endif
int pthread_getthreadid_np(void);
int pthread_main_np(void);
int pthread_set_name_np(pthread_t, const char *);   /* musl's <pthread.h> (_GNU_SOURCE) declares it int; FreeBSD: void */
int pthread_rename_np(pthread_t, const char *);
int pthread_getname_np(pthread_t, char *, size_t);
int pthread_suspend_np(pthread_t);
int pthread_resume_np(pthread_t);
int pthread_multi_np(void);
int pthread_single_np(void);
/* pthread_attr_get_np is already declared by musl's <pthread.h> */
#ifdef __cplusplus
}
#endif
#endif
EOH
grep -q '__sa_handler.__sa_sigaction' "$OO/include/signal.h" && echo ">>> toolchain headers fixed"
