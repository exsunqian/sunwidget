#include <sys/file.h>
#include "ProbeLockShim.h"
int probe_flock(int fd, int operation) { return flock(fd, operation); }
