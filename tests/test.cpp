#undef NDEBUG
#include <cassert>
#include <cstdio>
#include <cstring>
#include <iterator>
#include <windows.h>
#include <vise.h>
#include "Catalog.inc"
#include "SpeechSelector.h"
#include "Version.h"
using Select = bool (*)(void *,uint8_t *);
static Select speech;
static vise_key_fn key;
static vise_script_fn script;
static unsigned calls,events,unmatched;
static bool reject,wrongBuild,blocked;
static uint64_t mappedSize=0x0B06D000u;
static void *mainFiber;
static int mission,cutscene;
static int handle=1,exists=1,human=1,male=1;
static uint8_t pedOwner[0x100]{};
static void population(unsigned pop) {
    uint32_t flags=(pop<<18) | 0xffc3ffffu;
    std::memcpy(pedOwner+0xe8,&flags,4);
}
static bool original(void *,uint8_t *) { return !reject || ++calls>1; }
static void WINAPI worker(void *) { script(nullptr); }
static bool startsWith(vise_str_view_t text, const char *prefix) {
    const auto n=std::strlen(prefix);
    return text.len>=n && !std::memcmp(text.data,prefix,n);
}
static vise_host_api_v1 fakeHost() {
    vise_host_api_v1 h{};
    h.size=sizeof h; h.abi_major=VISE_ABI_MAJOR; h.abi_minor=VISE_ABI_MINOR;
    h.query_capability=[](void*,vise_str_view_t,int32_t *p){ *p=1; return VISE_OK; };
    h.is_menu_open=[](void*,int32_t *p){ *p=0; return VISE_OK; };
    h.target_image=[](void*,vise_target_image_info_v1 *i) {
        i->base_address=0x140000000; i->image_size=mappedSize;
        i->coff_timestamp=wrongBuild?1:1794606036;
        return VISE_OK;
    };
    h.log=[](void*,vise_log_level_t,vise_str_view_t s) {
        if (startsWith(s,"NPC Insults to Compliments selected")) ++events;
        if (startsWith(s,"NPC Insults to Compliments unmatched")) ++unmatched;
    };
    h.register_key=[](void*,vise_key_fn f,void*,vise_handle_t*){ key=f; return VISE_OK; };
    h.register_script=[](void*,vise_script_fn f,void*,vise_handle_t*){ script=f;return VISE_OK; };
    h.script_wait=[](void*,double){ SwitchToFiber(mainFiber); return VISE_OK; };
    h.invoke_native=[](void*,uint64_t id,vise_native_ctx_v1 *ctx) {
        assert(GetCurrentFiber()!=mainFiber);
        if (id==0x5649534553554231ULL) return VISE_OK;
        int value;
        if (id==0x5649534553544F02ULL || id==0x5729033625EDA6F2ULL) {
            assert(ctx->arg_count==0);
            value=id==0x5649534553544F02ULL ? mission : cutscene;
        } else {
            assert(!mission && !cutscene);
            const uint64_t first=0x1234567887654321ULL, second=male==1 ? 22 : 33;
            if (id==0x6471F11FF69D8A77ULL) {
                assert(!ctx->arg_count);
                if (handle==-1) return VISE_ERR_UNAVAILABLE;
                ctx->return_count=handle==-2 ? 1 : 2;
                ctx->returns[0]=handle ? first : 0;
                ctx->returns[1]=handle ? second : 0;
                return VISE_OK;
            }
            assert(handle==1 && ctx->arg_count==2 && ctx->args[0]==first && ctx->args[1]==second);
            if (id==0xD1F0E9882BD42914ULL) value=exists;
            else if (id==0x566D8862467FF9E2ULL) { assert(exists==1); value=human; }
            else { assert(id==0x8B7745B99260A055ULL && human==1 && exists==1); value=male; }
        }
        if (value==-1) return VISE_ERR_UNAVAILABLE;
        if (value==-2) return VISE_OK; // no result
        ctx->returns[0]=0x100 | value; // Only the low byte of a bool is significant.
        ctx->return_count=1;
        return VISE_OK;
    };
    h.register_hook=[](void*,const vise_hook_desc_v1 *d,vise_handle_t *out) {
        assert(d->target_rva==0x2a9cd10 && d->expected_len==19);
        if (blocked) return VISE_ERR_ALREADY_REGISTERED;
        speech=reinterpret_cast<Select>(d->detour);
        *d->original=reinterpret_cast<void*>(original);
        out->id=1;return VISE_OK;
    };
    h.unregister_hook=[](void*,vise_handle_t){return VISE_OK;};
    return h;
}
struct Request {
    uint8_t bytes[0x210]{};
    void put(unsigned i,uint32_t v) { std::memcpy(bytes+i,&v,4); }
    uint32_t get(unsigned i) const { uint32_t v;std::memcpy(&v,bytes+i,4);return v; }
    Request(uint32_t voice=0x851ab458,uint32_t line=0xad445f78) {
        put(0x118,voice);put(0x1f0,voice);put(0x130,line);put(0x154,99);
    }
    void unchanged(void *owner=pedOwner) {
        Request before=*this;
        assert(speech(owner,bytes) && !std::memcmp(bytes,before.bytes,sizeof bytes));
    }
};
static void testDeactivation(const wchar_t *path) {
    auto mod = LoadLibraryW(path);
    assert(mod);
    auto stop = reinterpret_cast<vise_plugin_entry_fn>((void*)GetProcAddress(mod, "vise_plugin_init"));
    assert(stop);
    uint8_t selector[sizeof reactions::entryBytes]{};
    auto host = fakeHost();
    host.ctx = selector;
    host.target_image = [](void *ctx, vise_target_image_info_v1 *image) {
        image->base_address = reinterpret_cast<uintptr_t>(ctx) - reactions::selectorRva;
        image->image_size = 0x0B073000u;
        image->coff_timestamp = 0x6AF783D4u;
        return VISE_OK;
    };
    host.register_hook = nullptr;
    host.register_script = nullptr;
    host.register_key = nullptr;
    host.log = [](void*, vise_log_level_t, vise_str_view_t message) {
        assert(startsWith(message, "NPC Insults to Compliments " MOD_VERSION " stopped | stock selector restored"));
    };
    vise_plugin_info_v1 info{};
    assert(stop(&host, &info) == VISE_ERR_UNAVAILABLE);
    std::memcpy(selector, reactions::entryBytes, sizeof selector);
    assert(stop(&host, &info) == VISE_OK);
    FreeLibrary(mod);
    puts("PASS deactivation requires restored selector bytes and registers no callbacks");
}
int wmain(int argc,wchar_t **argv) {
    assert(argc==3);
    testDeactivation(argv[2]);
    auto mod=LoadLibraryW(argv[1]); assert(mod);
    auto init=reinterpret_cast<vise_plugin_entry_fn>((void*)GetProcAddress(mod,"vise_plugin_init"));
    auto shutdown=reinterpret_cast<vise_plugin_shutdown_fn>((void*)GetProcAddress(mod,"vise_plugin_shutdown"));
    assert(init && shutdown);
    vise_plugin_info_v1 info{};auto h=fakeHost();
    for (const auto wrong:{0x0B06E000ull,0x0B544000ull,0x10B545000ull,
                           0x0B072000ull,0x0B074000ull,0x10B073000ull}) {
        mappedSize=wrong;
        assert(init(&h,&info)==VISE_ERR_NOT_SUPPORTED && !speech && !key && !script);
    }
    for (const auto size:{0x0B06D000u,0x0B545000u,0x0B073000u}) {
        mappedSize=size;
        wrongBuild=true;assert(init(&h,&info)==VISE_ERR_NOT_SUPPORTED && !speech);
        wrongBuild=false;blocked=true;assert(init(&h,&info)==VISE_ERR_NOT_SUPPORTED && !speech);
        blocked=false;assert(init(&h,&info)==VISE_OK && speech && key && script);
        shutdown(&h);
        speech=nullptr;key=nullptr;script=nullptr;
    }
    printf("PASS mapped images: VODKA, native LMB and Tequila Native PC\n");
    blocked=false;assert(init(&h,&info)==VISE_OK && speech && key && script);
    assert(startsWith(info.name,"NPC Insults to Compliments") && info.name.len==sizeof("NPC Insults to Compliments")-1);
    assert(info.version.len==std::strlen(MOD_VERSION) && !std::memcmp(info.version.data,MOD_VERSION,info.version.len));
    pedOwner[0x30]=3;population(5);
    Request().unchanged(); // scope not sampled yet
    mainFiber=ConvertThreadToFiber(nullptr);assert(mainFiber);
    auto f=CreateFiber(0,worker,nullptr);assert(f);
    SwitchToFiber(f);
    // Start the history model and DLL with the same empty history.
    unsigned total=0,changed=0,available=0,roof=0;
    for (size_t i=1;i<std::size(negative);++i) assert(negative[i-1].id<negative[i].id);
    unsigned checks=0,roadChecks=0,mappedChecks=0;
    unsigned maleHits=0,femaleHits=0,neutralHits=0;
    uint16_t global[3]{};
    for (const Bank &bank:banks) {
        uint16_t recent[3]{};
        bool lastCar=false;
        if (bank.other) assert(bank.other>=5);
        assert(bank.start+bank.cars+bank.other<=std::size(takes));
        bool active=false;
        for (size_t i=0;i<std::size(negative);++i) {
            bool has=(bank.mask[i/64]>>(i%64))&1;
            if (has) ++total;
            unsigned general=bank.start+bank.cars;
            unsigned end=general+bank.other;
            if (!has) { Request(bank.voice,negative[i].id).unchanged(); continue; }
            assert(bank.other);
            if (negative[i].id==0xc7a60290) {
                assert(negative[i].road);
                ++roof;
            }
            active=true;
            for (int sex:{1,0,-1}) {
                male=sex;
                SwitchToFiber(f);
                const auto eligible=[sex](const Take &t){
                    return t.address==Address::Any || (sex==1 && t.address==Address::Male) ||
                           (sex==0 && t.address==Address::Female);
                };
                for (auto originalTake:{0xffffffffu,0u,1u,2u,99u}) {
                    Request r(bank.voice,negative[i].id);
                    r.put(0x154,originalTake);
                    Request before=r;
                    assert(speech(pedOwner,r.bytes));
                    unsigned chosen=end;
                    for (unsigned j=bank.start;j<end;++j)
                        if (takes[j].id==r.get(0x130) && takes[j].number==r.get(0x154)) chosen=j;
                    assert(chosen<end && r.get(0x154)>0);
                    assert(eligible(takes[chosen]));
                    maleHits+=takes[chosen].address==Address::Male;
                    femaleHits+=takes[chosen].address==Address::Female;
                    neutralHits+=sex==-1;
                    const auto phrase=takes[chosen].phrase;
                    const bool car=chosen<general;
                    assert(!car || (negative[i].road && !lastCar));
                    for (auto prev:recent) assert(prev!=phrase);
                    // A phrase just used by someone else is only eligible if
                    // there is no locally and globally fresh general answer.
                    bool freshGeneral=false, freshMapped=false;
                    for (unsigned j=general;j<end;++j) {
                        if (!eligible(takes[j])) continue;
                        bool fresh=true;
                        for (auto prev:global) fresh &= prev!=takes[j].phrase;
                        for (auto prev:recent) fresh &= prev!=takes[j].phrase;
                        freshGeneral |= fresh;
                        freshMapped |= fresh && (negative[i].preferred & takes[j].pool);
                    }
                    if (freshMapped) {
                        assert(negative[i].preferred & takes[chosen].pool);
                        ++mappedChecks;
                    }
                    if (freshGeneral) for (auto prev:global) assert(prev!=phrase);
                    if (negative[i].road && bank.cars && !lastCar) {
                        for (unsigned j=bank.start;j<general;++j) {
                            if (!eligible(takes[j])) continue;
                            bool fresh=true;
                            for (auto prev:global) fresh &= prev!=takes[j].phrase;
                            for (auto prev:recent) fresh &= prev!=takes[j].phrase;
                            if (fresh) { assert(car); ++roadChecks; break; }
                        }
                    }
                    lastCar=car;
                    for (int t=2;t>0;--t) { recent[t]=recent[t-1]; global[t]=global[t-1]; }
                    recent[0]=global[0]=phrase;
                    ++checks;
                    before.put(0x130,r.get(0x130));before.put(0x154,r.get(0x154));
                    assert(!std::memcmp(r.bytes,before.bytes,sizeof r.bytes));
                }
            }
            ++changed;
        }
        assert(active==(bank.other!=0));
        if (bank.voice==0x226fb29b || bank.voice==0x5b386dbe) assert(!active);
        available+=active;
        for (unsigned j=bank.start;j<unsigned(bank.start+bank.cars+bank.other);++j)
            Request(bank.voice,takes[j].id).unchanged();
        // Friendly greetings, thanks, agreement, compliments and police speech.
        for (uint32_t id:{0x9c023ecau,0x697b520fu,0x5d3af41eu,0x0d9b88d6u,0xa71c23b5u,0x4605a67au})
            Request(bank.voice,id).unchanged();
    }
    assert(checks==total*15 && roadChecks>0 && mappedChecks>0);
    assert(maleHits && femaleHits && neutralHits==total*5);
    printf("PASS player switches: %u male-specific, %u female-specific, %u unknown player selections\n",maleHits,femaleHits,neutralHits);
    printf("PASS variety: %u selections, %u mapped checks, %u preferred car lines, no repeats within three replies per voice\n",checks,mappedChecks,roadChecks);
    assert(available==402 && total==113524 && changed==total && roof==181);
    // Lose the handle or a native result just after playing as a known character.
    const Bank *mixed=nullptr;
    for (const auto &bank:banks) if (bank.voice==0x005046b0) mixed=&bank;
    assert(mixed && mixed->other);
    unsigned trigger=0;
    while (trigger<std::size(negative) && !(mixed->mask[trigger/64]>>(trigger%64)&1)) ++trigger;
    assert(trigger<std::size(negative));
    for (int *state:{&handle,&exists,&human,&male}) {
        for (int invalid:{0,-1,-2}) {
            if (state==&male && !invalid) continue;
            male=1;
            SwitchToFiber(f);
            *state=invalid;
            SwitchToFiber(f);
            for (int n=0;n<20;++n) {
                Request r(mixed->voice,negative[trigger].id);
                assert(speech(pedOwner,r.bytes));
                bool neutral=false;
                for (unsigned j=mixed->start;j<unsigned(mixed->start+mixed->cars+mixed->other);++j)
                    if (takes[j].id==r.get(0x130) && takes[j].number==r.get(0x154))
                        neutral=takes[j].address==Address::Any;
                assert(neutral);
            }
            *state=1;
        }
    }
    SwitchToFiber(f);
    auto replaced=[](){
        Request r;
        assert(speech(pedOwner,r.bytes) && r.get(0x130)!=0xad445f78);
    };
    for (int *state:{&mission,&cutscene}) {
        for (int blockedState:{1,-1,-2}) {
            replaced();
            *state=blockedState;SwitchToFiber(f);Request().unchanged();
            *state=0;SwitchToFiber(f);
        }
    }
    Request().unchanged(nullptr);
    pedOwner[0x30]=2;Request().unchanged();pedOwner[0x30]=3;
    for (unsigned pop=0;pop<16;++pop) {
        population(pop);
        if (pop>=3 && pop<=5) replaced();
        else Request().unchanged();
    }
    population(5);
    // Trigger categories previously reported during road and pedestrian encounters.
    for (uint32_t id:{0xc7a60290u,0x4a40c1d9u,0x6d5ccacfu,0xad445f78u,0x678b6e8bu,
                      0x2e3edb2du,0x54c371b1u,0xdccc9256u,0x61fdbbafu,0x0056b23eu,
                      0xcc882343u,0xcb9273d2u,0xdf31bbd5u,0xa37eb533u,0x14cec29fu,0x2b43ee17u,
                      0xd773d005u,0xbfbaa6d8u,0xf2521cf2u,0x2d2c7559u}) {
        bool present=false;
        for (const auto &line:negative) present|=line.id==id;
        assert(present);
    }
    for (uint32_t v:{0x257e5bacu,0x2fe5af54u,0u,0x12345678u}) Request(v).unchanged();
    for (unsigned offset:{0x118u,0x138u,0x1d8u}) { Request r;r.put(offset,1);r.unchanged(); }
    Request(0x851ab458,0xfeed1234).unchanged();
    reject=true;Request().unchanged();assert(calls==2);reject=false;
    SwitchToFiber(f);assert(!events && !unmatched);
    key(nullptr,VK_F7,1,VISE_KEY_MOD_CTRL);Request().unchanged();
    key(nullptr,VK_F7,1,VISE_KEY_MOD_CTRL|VISE_KEY_MOD_REPEAT);Request().unchanged();
    key(nullptr,VK_F7,1,VISE_KEY_MOD_CTRL);
    key(nullptr,VK_F8,1,VISE_KEY_MOD_CTRL);
    Request(0x851ab458,0xfeed1234).unchanged();
    Request r;assert(speech(pedOwner,r.bytes));SwitchToFiber(f);assert(events==1 && unmatched==1);
    key(nullptr,VK_F8,1,VISE_KEY_MOD_CTRL);Request r2;
    assert(speech(pedOwner,r2.bytes));SwitchToFiber(f);assert(events==1);
    DeleteFiber(f);ConvertFiberToThread();
    shutdown(&h);FreeLibrary(mod);
    printf("PASS DLL: 704 voices x %zu rules, %u/%u supported pairs, %u banks; mission/cutscene, population, exclusions, rollback, toggles and debug log\n",std::size(negative),changed,total,available);
}
