#include "ArchiveBridge.h"
#include <archive.h>
#include <archive_entry.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/statvfs.h>

// The caller owns a fresh private staging directory. Reject traversal and links.
static int safe_name(const char *p) {
    if (!p || !*p || *p == '/' || strchr(p, '\\') || strchr(p, ':')) return 0;
    while (*p) {
        while (*p == '/') p++;
        const char *q = p;
        while (*p && *p != '/') p++;
        if (p-q == 2 && q[0]=='.' && q[1]=='.') return 0;
    }
    return 1;
}
static void seterr(char *out, size_t size, const char *message) {
    if (size) snprintf(out,size,"%s",message ? message : "Archive error");
}
// Require the ZIP end-of-central-directory marker in the final volume.
// Streaming ZIP readers can otherwise accept an archive missing its directory.
static int zip_end_present(const char **paths) {
    unsigned char signature[4];
    FILE *f=fopen(paths[0],"rb");
    if (!f) return 0;
    size_t n=fread(signature,1,4,f); fclose(f);
    if (n<4 || signature[0]!='P' || signature[1]!='K') return 1; // RAR
    size_t last=0; while(paths[last+1]) last++;
    f=fopen(paths[last],"rb"); if(!f) return 0;
    if(fseeko(f,0,SEEK_END)!=0) { fclose(f); return 0; }
    off_t size=ftello(f);
    if(size<22) { fclose(f); return 0; }
    size_t length=(size>65557) ? 65557 : (size_t)size;
    unsigned char *tail=malloc(length);
    if(!tail) { fclose(f); return 0; }
    int valid=0;
    if(fseeko(f,-(off_t)length,SEEK_END)==0 && fread(tail,1,length,f)==length) {
        for(size_t i=length-22;;i--) {
            if(!memcmp(tail+i,"PK\005\006",4)) {
                size_t comment=(size_t)tail[i+20]+256u*tail[i+21];
                if(i+22+comment==length) { valid=1; break; }
            }
            if(i==0) break;
        }
    }
    free(tail); fclose(f); return valid;
}
int td_extract(const char **paths, const char *root, const char *password,
               td_archive_progress progress, void *context, char *error, size_t error_size) {
    if (!paths || !paths[0] || !zip_end_present(paths)) { seterr(error,error_size,"Incomplete ZIP: missing final directory"); return -1; }
    // iOS exposes its container through /var -> /private/var. Resolve only
    // the trusted, freshly created staging root; never resolve archive entries.
    // Keep libarchive's symlink/traversal checks enabled for every output.
    char *canonical_root=realpath(root,NULL);
    if (!canonical_root) { seterr(error,error_size,"Cannot resolve extraction destination"); return -1; }
    root=canonical_root;
    struct archive *a = archive_read_new(), *disk = archive_write_disk_new();
    struct archive_entry *entry;
    uint64_t written=0;
    uint64_t declared_total=0;
    uint64_t last_space_check=0;
    int count=0, status, result=-1;
    if (!a || !disk) { seterr(error,error_size,"Out of memory"); goto done; }
    // Register every format/filter compiled into this libarchive build. The build
    // currently links the project's existing static libarchive dependency.
    archive_read_support_filter_all(a);
    archive_read_support_format_all(a);
    if (password && *password) archive_read_add_passphrase(a,password);
    archive_write_disk_set_options(disk, ARCHIVE_EXTRACT_SECURE_SYMLINKS |
          ARCHIVE_EXTRACT_SECURE_NODOTDOT | ARCHIVE_EXTRACT_NO_OVERWRITE);
    if (archive_read_open_filenames(a,paths,128*1024)!=ARCHIVE_OK) {
        seterr(error,error_size,archive_error_string(a)); goto done;
    }
    while ((status=archive_read_next_header(a,&entry))==ARCHIVE_OK) {
        if (progress && !progress(context,written,count)) {
            seterr(error,error_size,"Cancelled"); goto done;
        }
        const char *path=archive_entry_pathname(entry);
        mode_t kind=archive_entry_filetype(entry);
        if (!safe_name(path) || archive_entry_symlink(entry) || archive_entry_hardlink(entry)
            || (kind!=AE_IFREG && kind!=AE_IFDIR)) {
            seterr(error,error_size,"Unsafe archive entry (path or link)"); goto done;
        }
        if (archive_entry_is_encrypted(entry)>0 && (!password || !*password)) {
            seterr(error,error_size,"Password required"); goto done;
        }
        if (kind==AE_IFREG && archive_entry_size_is_set(entry) && archive_entry_size(entry)>0) {
            uint64_t entry_size=(uint64_t)archive_entry_size(entry);
            if (UINT64_MAX-declared_total < entry_size) {
                seterr(error,error_size,"Archive output size overflow"); goto done;
            }
            declared_total += entry_size;
            struct statvfs fs;
            if (statvfs(root,&fs)==0) {
                uint64_t available=(uint64_t)fs.f_bavail*(uint64_t)fs.f_frsize;
                const uint64_t reserve=512ULL*1024ULL*1024ULL;
                uint64_t remaining=declared_total>written ? declared_total-written : 0;
                if (available < reserve || remaining > available-reserve) {
                    seterr(error,error_size,"Insufficient free disk space for the remaining extracted data"); goto done;
                }
            }
        }
        size_t n=strlen(root)+strlen(path)+2;
        char *full=malloc(n);
        if (!full) { seterr(error,error_size,"Out of memory"); goto done; }
        snprintf(full,n,"%s/%s",root,path);
        archive_entry_set_pathname(entry,full); free(full);
        archive_entry_set_perm(entry,kind==AE_IFDIR ? 0700 : 0600);
        if (archive_write_header(disk,entry)!=ARCHIVE_OK) {
            seterr(error,error_size,archive_error_string(disk)); goto done;
        }
        const void *buffer; size_t size; int64_t offset;
        while ((status=archive_read_data_block(a,&buffer,&size,&offset))==ARCHIVE_OK) {
            if (archive_write_data_block(disk,buffer,size,offset)!=ARCHIVE_OK) {
                seterr(error,error_size,archive_error_string(disk)); goto done;
            }
            if (UINT64_MAX-written < size) { seterr(error,error_size,"Extracted byte counter overflow"); goto done; }
            written += size;
            // Recheck available space periodically for unknown-size entries and sparse files.
            if (written-last_space_check >= 256ULL*1024ULL*1024ULL) {
                last_space_check=written;
                struct statvfs fs;
                if (statvfs(root,&fs)==0) {
                    uint64_t available=(uint64_t)fs.f_bavail*(uint64_t)fs.f_frsize;
                    const uint64_t reserve=512ULL*1024ULL*1024ULL;
                    if (available < reserve) { seterr(error,error_size,"Storage Guard stopped extraction to preserve 512 MiB free space"); goto done; }
                }
            }
            if (progress && !progress(context,written,count)) {
                seterr(error,error_size,"Cancelled"); goto done;
            }
        }
        if (status!=ARCHIVE_EOF) { seterr(error,error_size,archive_error_string(a)); goto done; }
        if (archive_write_finish_entry(disk)!=ARCHIVE_OK) {
            seterr(error,error_size,archive_error_string(disk)); goto done;
        }
        count++;
    }
    if (status!=ARCHIVE_EOF) { seterr(error,error_size,archive_error_string(a)); goto done; }
    if (!count) { seterr(error,error_size,"Empty or unreadable archive"); goto done; }
    if (archive_read_close(a)!=ARCHIVE_OK) { seterr(error,error_size,archive_error_string(a)); goto done; }
    if (archive_write_close(disk)!=ARCHIVE_OK) { seterr(error,error_size,archive_error_string(disk)); goto done; }
    result=0;
done:
    if (a) archive_read_free(a);
    if (disk) archive_write_free(disk);
    free(canonical_root);
    return result;
}
