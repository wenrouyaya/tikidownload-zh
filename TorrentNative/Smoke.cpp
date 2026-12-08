// Host-only integration test: isolated seed and downloader on loopback.
// Not included in the iOS app; uses the real bridge implementation.
#include "TorrentBridge.cpp"
#include <libtorrent/create_torrent.hpp>
#include <libtorrent/bencode.hpp>
#include <libtorrent/address.hpp>
#include <filesystem>
#include <chrono>
#include <thread>
#include <iterator>
#include <iostream>
namespace fs = std::filesystem;
using namespace std::chrono_literals;
int main(int argc,char** argv) {
    bool offline=argc>1 && std::string(argv[1])=="--offline";
    auto root=fs::temp_directory_path()/("tiki-torrent-smoke-"+std::to_string(std::chrono::steady_clock::now().time_since_epoch().count()));
    fs::create_directories(root/"seed");
    fs::create_directories(root/"download");
    try {
        std::string payload;
        for(int i=0;i<256*1024;++i) payload.push_back(char(i%251));
        { std::ofstream f(root/"seed"/"payload.bin",std::ios::binary); f.write(payload.data(),payload.size()); }
        if(offline) fs::copy_file(root/"seed"/"payload.bin",root/"download"/"payload.bin");
        lt::file_storage files; files.add_file("payload.bin",payload.size());
        lt::create_torrent creator(files,16*1024,lt::create_torrent::v1_only);
        lt::set_piece_hashes(creator,(root/"seed").string());
        auto path=(root/"sample.torrent").string(), out=(root/"download").string(), resume=(root/"resume").string();
        { std::ofstream f(path,std::ios::binary); lt::bencode(std::ostream_iterator<char>(f),creator.generate()); }
        lt::settings_pack ss;
        ss.set_str(lt::settings_pack::listen_interfaces,"127.0.0.1:0");
        ss.set_bool(lt::settings_pack::enable_dht,false);
        ss.set_bool(lt::settings_pack::enable_lsd,false);
        ss.set_bool(lt::settings_pack::enable_upnp,false);
        ss.set_bool(lt::settings_pack::enable_natpmp,false);
        lt::session seed{lt::session_params(std::move(ss))};
        lt::add_torrent_params p; p.ti=std::make_shared<lt::torrent_info>(path); p.save_path=(root/"seed").string();
        p.flags |= lt::torrent_flags::seed_mode;
        p.flags &= ~(lt::torrent_flags::paused|lt::torrent_flags::auto_managed);
        auto seeder=seed.add_torrent(p);
        char e[2048]={},n[2048]={}; TDTorrentStatus status{};
        auto require=[&](bool ok,char const* msg){ if(!ok) throw std::runtime_error(std::string(msg)+": "+e); };
        require(td_torrent_start("",e,sizeof(e))==0,"start");
        for (int mode=0;mode<3;++mode) {
            td_torrent_profile(mode);
            require(session->get_settings().get_int(lt::settings_pack::connections_limit)==(mode==0?60:mode==2?250:160),"profile limit");
        }
        lt::settings_pack local; local.set_bool(lt::settings_pack::enable_dht,false); session->apply_settings(local);
        require(td_torrent_add("sample",path.c_str(),0,out.c_str(),resume.c_str(),0,e,sizeof(e))==0,"add");
        if(offline) {
            require(td_torrent_status("sample",&status,n,sizeof(n),e,sizeof(e))==0 && status.total==(int64_t)payload.size(),"metadata size");
            require(td_torrent_add("duplicate",path.c_str(),0,out.c_str(),resume.c_str(),0,e,sizeof(e))!=0,"duplicate rejection");
            require(td_torrent_pause("sample",1,e,sizeof(e))==0,"pause");
            require(td_torrent_status("sample",&status,n,sizeof(n),e,sizeof(e))==0 && status.state==3,"paused status");
            require(td_torrent_pause("sample",0,e,sizeof(e))==0,"resume");
            for(int i=0;i<30 && !fs::exists(resume);++i) { td_torrent_tick(1); std::this_thread::sleep_for(100ms); }
            require(fs::exists(resume),"resume checkpoint");
            require(td_torrent_remove("sample",e,sizeof(e))==0,"remove");
            std::ifstream file(root/"download"/"payload.bin",std::ios::binary);
            std::string kept((std::istreambuf_iterator<char>(file)),{});
            require(kept==payload,"remove did not modify payload");
            fs::remove_all(root);
            std::cout<<"PASS: metadata import, duplicate rejection, pause/resume commands, resume checkpoint and non-destructive removal (no transfer)\n";
            return 0;
        } else {
            require(td_torrent_pause("sample",1,e,sizeof(e))==0,"pause");
            require(td_torrent_status("sample",&status,n,sizeof(n),e,sizeof(e))==0 && status.state==3,"paused status");
            require(td_torrent_pause("sample",0,e,sizeof(e))==0,"resume");
        }
        for(int i=0;i<250;++i) {
            td_torrent_tick(i%20==0);
            require(td_torrent_status("sample",&status,n,sizeof(n),e,sizeof(e))==0,"status");
            if(status.state==4) break;
            if(status.state==5) throw std::runtime_error(e);
            if(!offline && i>=30 && seed.listen_port()==0) throw std::runtime_error("No usable network listen port in test environment");
            if(!offline && i%20==0 && seed.listen_port()>0) {
                jobs.at("sample").handle.connect_peer(lt::tcp::endpoint(lt::make_address("127.0.0.1"),seed.listen_port()));
            }
            std::this_thread::sleep_for(100ms);
        }
        require(status.state==4 && status.done==(int64_t)payload.size(),"completion");
        std::ifstream f(root/"download"/"payload.bin",std::ios::binary);
        std::string result((std::istreambuf_iterator<char>(f)),{});
        require(result==payload,"byte comparison");
        for(int i=0;i<30 && !fs::exists(resume);++i) { td_torrent_tick(1); std::this_thread::sleep_for(100ms); }
        require(fs::exists(resume),"resume checkpoint");
        require(td_torrent_remove("sample",e,sizeof(e))==0 && fs::exists(root/"download"/"payload.bin"),"remove keeps data");
        fs::remove_all(root);
        std::cout<<"PASS: real BitTorrent peer transfer, pause/resume, payload integrity, checkpoint and non-destructive removal\n";
    } catch(std::exception const& e) {
        std::cerr<<"FAIL: "<<e.what()<<"; artifacts: "<<root<<"\n"; return 1;
    }
}
