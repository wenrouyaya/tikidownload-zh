#include "../TikiDownload/TorrentBridge.h"
#include <libtorrent/session.hpp>
#include <libtorrent/session_params.hpp>
#include <libtorrent/add_torrent_params.hpp>
#include <libtorrent/torrent_info.hpp>
#include <libtorrent/torrent_handle.hpp>
#include <libtorrent/torrent_status.hpp>
#include <libtorrent/torrent_flags.hpp>
#include <libtorrent/settings_pack.hpp>
#include <libtorrent/magnet_uri.hpp>
#include <libtorrent/alert_types.hpp>
#include <libtorrent/read_resume_data.hpp>
#include <libtorrent/write_resume_data.hpp>
#include <libtorrent/file_storage.hpp>
#include <libtorrent/download_priority.hpp>
#include <libtorrent/posix_disk_io.hpp>
#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <memory>
#include <stdexcept>
#include <string>
#include <unordered_map>
#include <vector>
namespace lt = libtorrent;
namespace {
struct Job {
    lt::torrent_handle handle;
    std::string resume;
    bool paused=false, completed=false, validated=false, pending_save=false, running=false;
    unsigned long long sequence=0;
    std::string fatal;
};
std::unique_ptr<lt::session> session;
std::unordered_map<std::string, Job> jobs;
unsigned long long sequence=0;

void copy(char *out, size_t n, std::string const& s) {
    if (out && n) snprintf(out,n,"%s",s.c_str());
}
template<class F> int protect(char *error, size_t n, F fn) {
    try { copy(error,n,""); fn(); return 0; }
    catch(std::exception const& e) { copy(error,n,e.what()); return -1; }
    catch(...) { copy(error,n,"Native torrent error"); return -1; }
}
Job& job(char const* id) {
    auto it=jobs.find(id);
    if (it==jobs.end() || !it->second.handle.is_valid()) throw std::runtime_error("Torrent not loaded");
    return it->second;
}
void validate(lt::torrent_info const& ti) {
    auto const& files=ti.files();
    if(files.num_files()<=0 || files.num_files()>100000 || ti.num_pieces()>4000000)
        throw std::runtime_error("Torrent metadata exceeds safe limits");
    for(int i=0;i<files.num_files();++i) {
        auto const index=lt::file_index_t{i};
        auto const path=files.file_path(index);
        if (path.empty() || path[0]=='/' || path.find('\\')!=std::string::npos ||
            path==".." || path.rfind("../",0)==0 || path.find("/../")!=std::string::npos ||
            (path.size()>=3 && path.compare(path.size()-3,3,"/..")==0) ||
            bool(files.file_flags(index)&lt::file_storage::flag_symlink))
            throw std::runtime_error("Unsafe torrent file path or symbolic link");
    }
}
void checkpoint(Job& j) {
    if(j.pending_save || !j.handle.is_valid()) return;
    j.handle.save_resume_data(lt::torrent_handle::save_info_dict);
    j.pending_save=true;
}
void stop(Job& j) {
    j.handle.unset_flags(lt::torrent_flags::auto_managed);
    j.handle.pause();
    j.running=false;
}
void schedule() {
    int active=0;
    std::vector<Job*> waiting;
    for(auto& kv:jobs) {
        auto& j=kv.second;
        if(j.running) ++active;
        else if(!j.paused && !j.completed && j.fatal.empty()) waiting.push_back(&j);
    }
    std::sort(waiting.begin(),waiting.end(),[](Job* a,Job* b){return a->sequence<b->sequence;});
    for(auto* j:waiting) {
        if(active>=2) break;
        j->handle.resume();
        j->running=true;
        ++active;
    }
}
void inspect(Job& j) {
    if(!j.validated && j.fatal.empty()) {
        if(auto info=j.handle.torrent_file()) {
            try { validate(*info); j.validated=true;
                j.handle.prioritize_files(std::vector<lt::download_priority_t>(info->files().num_files(),lt::default_priority));
                j.handle.unset_flags(lt::torrent_flags::upload_mode|lt::torrent_flags::default_dont_download);
                checkpoint(j);
            } catch(std::exception const& e) { j.fatal=e.what(); stop(j); }
        }
    }
    auto s=j.handle.status();
    if(s.errc && j.running) { j.paused=true; stop(j); checkpoint(j); }
    if(s.is_seeding && !j.completed && j.validated && j.fatal.empty()) {
        j.completed=true; stop(j); checkpoint(j);
    }
}
void drain() {
    if(!session) return;
    std::vector<lt::alert*> alerts;
    session->pop_alerts(&alerts);
    for(auto* a:alerts) {
        auto* saved=lt::alert_cast<lt::save_resume_data_alert>(a);
        auto* failed=lt::alert_cast<lt::save_resume_data_failed_alert>(a);
        if(!saved && !failed) continue;
        for(auto& kv:jobs) {
            auto& j=kv.second;
            if(j.handle!=(saved ? saved->handle : failed->handle)) continue;
            j.pending_save=false;
            if(saved) {
                auto bytes=lt::write_resume_data_buf(saved->params);
                auto tmp=j.resume+".tmp";
                std::ofstream f(tmp,std::ios::binary|std::ios::trunc);
                f.write(bytes.data(),static_cast<std::streamsize>(bytes.size())); f.close();
                if(f) std::rename(tmp.c_str(),j.resume.c_str());
                else std::remove(tmp.c_str());
            }
            break;
        }
    }
}
}
extern "C" int td_torrent_start(char const* ca_file,char* err,size_t n) {
    return protect(err,n,[&]{
        if(session) return;
        if(ca_file && *ca_file) setenv("SSL_CERT_FILE",ca_file,0);
        lt::settings_pack s;
        s.set_str(lt::settings_pack::user_agent,"TikiDownload/1.8.0");
        s.set_str(lt::settings_pack::listen_interfaces,"0.0.0.0:0,[::]:0");
        s.set_bool(lt::settings_pack::enable_dht,true);
        s.set_bool(lt::settings_pack::enable_lsd,false);
        s.set_bool(lt::settings_pack::enable_upnp,false);
        s.set_bool(lt::settings_pack::enable_natpmp,false);
        s.set_bool(lt::settings_pack::dont_count_slow_torrents,false);
        s.set_int(lt::settings_pack::connections_limit,160);
        s.set_int(lt::settings_pack::connection_speed,25);
        s.set_int(lt::settings_pack::max_pex_peers,100);
        s.set_int(lt::settings_pack::active_downloads,2);
        s.set_int(lt::settings_pack::active_seeds,0);
        s.set_int(lt::settings_pack::active_limit,2);
        s.set_int(lt::settings_pack::active_checking,1);
        s.set_int(lt::settings_pack::auto_manage_interval,1);
        s.set_int(lt::settings_pack::upload_rate_limit,1024*1024);
        s.set_int(lt::settings_pack::alert_mask,static_cast<int>(static_cast<uint32_t>(lt::alert_category::error|lt::alert_category::storage|lt::alert_category::status)));
        lt::session_params params(std::move(s));
        params.disk_io_constructor=lt::posix_disk_io_constructor;
        session=std::make_unique<lt::session>(std::move(params));
    });
}
extern "C" int td_torrent_add(char const* id,char const* source,int32_t magnet,
    char const* output,char const* resume_file,int32_t paused,char* err,size_t n) {
    return protect(err,n,[&]{
        if(!session) throw std::runtime_error("Torrent engine not initialized");
        if(jobs.count(id)) return;
        lt::error_code ec;
        lt::add_torrent_params original;
        if(magnet) original=lt::parse_magnet_uri(source,ec);
        else original.ti=std::make_shared<lt::torrent_info>(source,ec);
        if(ec) throw std::runtime_error(ec.message());
        auto hash=original.ti ? original.ti->info_hashes() : original.info_hashes;
        if(original.ti) validate(*original.ti);
        auto params=original;
        std::ifstream f(resume_file,std::ios::binary|std::ios::ate);
        if(f && f.tellg()>0 && f.tellg()<64*1024*1024) {
            auto len=static_cast<size_t>(f.tellg()); f.seekg(0);
            std::vector<char> bytes(len); f.read(bytes.data(),static_cast<std::streamsize>(len));
            if(f) {
                auto saved=lt::read_resume_data(lt::span<char const>(bytes.data(),bytes.size()),ec);
                if(!ec && saved.info_hashes==hash) {
                    if(original.ti) saved.ti=original.ti;
                    if(saved.ti) validate(*saved.ti);
                    params=std::move(saved);
                }
                ec.clear();
            }
        }
        bool validated=bool(params.ti);
        params.save_path=output;
        params.storage_mode=lt::storage_mode_sparse;
        // Do not trust paths/renames from resume files, nor enable unverified seed mode.
        params.renamed_files.clear();
        params.file_priorities.clear();
        params.flags &= ~(lt::torrent_flags::seed_mode|lt::torrent_flags::share_mode|lt::torrent_flags::upload_mode|lt::torrent_flags::paused|lt::torrent_flags::auto_managed|lt::torrent_flags::no_verify_files|lt::torrent_flags::default_dont_download);
        params.flags |= lt::torrent_flags::duplicate_is_error;
        if(!validated) params.flags |= lt::torrent_flags::upload_mode|lt::torrent_flags::default_dont_download;
        params.flags |= lt::torrent_flags::paused;
        auto h=session->add_torrent(std::move(params),ec);
        if(ec) throw std::runtime_error(ec.message());
        Job j; j.handle=h; j.resume=resume_file; j.paused=paused!=0; j.validated=validated; j.sequence=++sequence;
        jobs.emplace(id,std::move(j));
        schedule();
    });
}
extern "C" int td_torrent_status(char const* id,TDTorrentStatus* result,char* name,size_t nn,char* err,size_t n) {
    int rc=protect(err,n,[&]{
        auto& j=job(id); inspect(j);
        auto s=j.handle.status();
        result->done=s.total_wanted_done; result->total=s.total_wanted;
        result->down_rate=s.download_payload_rate; result->up_rate=s.upload_payload_rate;
        result->peers=s.num_peers; result->seeds=s.num_seeds; result->progress_ppm=s.progress_ppm;
        copy(name,nn,s.name);
        result->state=0;
        if(!j.fatal.empty() || s.errc) { result->state=5; copy(err,n,!j.fatal.empty()?j.fatal:s.errc.message()); }
        else if(j.completed || (s.is_seeding && j.validated)) result->state=4;
        else if(j.paused) result->state=3;
        else if(!j.running) result->state=0;
        else if(s.state==lt::torrent_status::checking_files || s.state==lt::torrent_status::checking_resume_data) result->state=2;
        else if(!s.has_metadata) result->state=6;
        else if(bool(s.flags&lt::torrent_flags::paused)) result->state=0;
        else result->state=1;
    });
    return rc;
}
extern "C" int td_torrent_pause(char const* id,int32_t pause,char* err,size_t n) {
    return protect(err,n,[&]{
        auto& j=job(id);
        if(!j.fatal.empty()) throw std::runtime_error(j.fatal);
        if(j.completed) return;
        j.paused=pause!=0;
        if(j.paused) { stop(j); checkpoint(j); }
        else { j.handle.clear_error(); }
        schedule();
    });
}
extern "C" int td_torrent_remove(char const* id,char* err,size_t n) {
    return protect(err,n,[&]{
        auto it=jobs.find(id); if(it==jobs.end()) return;
        session->remove_torrent(it->second.handle); // intentionally keep downloaded files
        jobs.erase(it);
        if(jobs.empty()) session.reset();
        else schedule();
    });
}
extern "C" void td_torrent_tick(int32_t save) {
    try {
        drain();
        for(auto& kv:jobs) { inspect(kv.second); if(save) checkpoint(kv.second); }
        schedule();
        drain();
    } catch(...) {}
}

extern "C" void td_torrent_profile(int32_t profile) {
    if (!session) return;
    try {
        lt::settings_pack s;
        s.set_int(lt::settings_pack::connections_limit, profile==0 ? 60 : profile==2 ? 250 : 160);
        s.set_int(lt::settings_pack::connection_speed, profile==0 ? 10 : profile==2 ? 40 : 25);
        s.set_int(lt::settings_pack::max_queued_disk_bytes, profile==0 ? 2*1024*1024 : profile==2 ? 8*1024*1024 : 4*1024*1024);
        s.set_int(lt::settings_pack::upload_rate_limit, profile==0 ? 512*1024 : profile==2 ? 2*1024*1024 : 1024*1024);
        session->apply_settings(std::move(s));
    } catch (...) {}
}
