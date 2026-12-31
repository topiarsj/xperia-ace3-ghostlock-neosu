/* [AI-GENERATED] 本文件由 AI（WorkBuddy）生成，仅作个人研究记录。 */
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <stdint.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/syscall.h>

#define SYS_INIT_MODULE 105
#define SHN_UNDEF 0
#define SHN_ABS 0xfff1
#define SHT_SYMTAB 2

static uint16_t g16(const unsigned char *p, size_t o) { uint16_t v; memcpy(&v, p + o, 2); return v; }
static uint32_t g32(const unsigned char *p, size_t o) { uint32_t v; memcpy(&v, p + o, 4); return v; }
static uint64_t g64(const unsigned char *p, size_t o) { uint64_t v; memcpy(&v, p + o, 8); return v; }
static void p16(unsigned char *p, size_t o, uint16_t v) { memcpy(p + o, &v, 2); }
static void p64(unsigned char *p, size_t o, uint64_t v) { memcpy(p + o, &v, 8); }

struct ksym { char *name; unsigned long long addr; };
static struct ksym *ks; static size_t nks;

static int load_kallsyms(void) {
    FILE *f = fopen("/proc/kallsyms", "r");
    if (!f) { perror("kallsyms"); return -1; }
    char line[512];
    ks = malloc(sizeof(*ks) * 300000);
    nks = 0;
    while (fgets(line, sizeof line, f)) {
        unsigned long long addr; char type; char name[256];
        if (sscanf(line, "%llx %c %255s", &addr, &type, name) != 3) break;
        /* stop at module symbols: they have a 4th field "[module]" */
        {
            char extra[16];
            if (sscanf(line, "%*x %*c %*s %15s", extra) == 1) break;
        }
        /* truncate at '$' or ".llvm." like ksuinit does */
        char *d = strchr(name, '$');
        char *l = strstr(name, ".llvm.");
        if (d) *d = 0;
        if (l && (!d || l < d)) *l = 0;
        ks[nks].name = strdup(name);
        ks[nks].addr = addr;
        nks++;
    }
    fclose(f);
    return 0;
}

int main(int argc, char **argv) {
    /* args: ko [params...] */
    if (argc < 2) { fprintf(stderr, "usage: %s ko [params]\n", argv[0]); return 2; }
    const char *params = argc > 2 ? argv[2] :
        "allow_shell=1 block_modules=vr,vklp,oplus_secure_guard,oplus_secure_guard_new,mkp";
    FILE *f = fopen(argv[1], "rb");
    if (!f) { perror("open ko"); return 2; }
    fseek(f, 0, SEEK_END); long sz = ftell(f); fseek(f, 0, SEEK_SET);
    unsigned char *buf = malloc(sz);
    if (fread(buf, 1, sz, f) != (size_t)sz) { perror("read"); return 2; }
    fclose(f);

    /* ELF sections */
    uint64_t shoff = g64(buf, 0x28);
    uint16_t shentsize = g16(buf, 0x3A), shnum = g16(buf, 0x3C);

    if (load_kallsyms() != 0) return 2;
    printf("kallsyms kernel syms=%zu (first=%s@%llx)\n", nks, nks ? ks[0].name : "-", nks ? ks[0].addr : 0);

    /* find symtab */
    int symidx = -1;
    for (int i = 0; i < shnum; i++) {
        const unsigned char *sh = buf + shoff + i * shentsize;
        if (g32(sh, 4) == SHT_SYMTAB) { symidx = i; break; }
    }
    if (symidx < 0) { fprintf(stderr, "no symtab\n"); return 2; }
    const unsigned char *sh = buf + shoff + symidx * shentsize;
    uint64_t symoff = g64(sh, 0x18), symsz = g64(sh, 0x20);
    uint32_t link = g32(sh, 0x28);
    const unsigned char *shl = buf + shoff + link * shentsize;
    uint64_t stroff = g64(shl, 0x18);
    size_t nsyms = symsz / 24;

    /* count undefined + unique names */
    size_t nundef = 0;
    for (size_t i = 1; i < nsyms; i++) {
        const unsigned char *s = buf + symoff + i * 24;
        if (g16(s, 6) == SHN_UNDEF && g32(s, 0) != 0) nundef++;
    }
    printf("symtab: %zu syms, %zu undefined\n", nsyms, nundef);

    /* iterate kallsyms once, resolve undefined names */
    size_t bound = 0, missing = 0;
    /* record bound addresses by name for reporting */
    for (size_t k = 0; k < nks; k++) {
        for (size_t i = 1; i < nsyms; i++) {
            unsigned char *s = buf + symoff + i * 24;
            if (g16(s, 6) != SHN_UNDEF) continue;
            uint32_t no = g32(s, 0); if (!no) continue;
            const char *nm = (const char *)(buf + stroff + no);
            if (strcmp(nm, ks[k].name) == 0) {
                p16(s, 6, SHN_ABS);
                p64(s, 8, ks[k].addr);
                bound++;
            }
        }
    }
    for (size_t i = 1; i < nsyms; i++) {
        unsigned char *s = buf + symoff + i * 24;
        if (g16(s, 6) == SHN_UNDEF) {
            uint32_t no = g32(s, 0);
            if (no) printf("MISSING: %s\n", (const char *)(buf + stroff + no));
            missing++;
        }
    }
    printf("bound=%zu missing=%zu\n", bound, missing);

    errno = 0;
    long ret = syscall(SYS_INIT_MODULE, buf, (unsigned long)sz, params);
    int e = errno;
    printf("init_module(%s, %ld bytes) ret=%ld errno=%d (%s)\n", argv[1], sz, ret, e, strerror(e));
    return ret == 0 ? 0 : 1;
}
