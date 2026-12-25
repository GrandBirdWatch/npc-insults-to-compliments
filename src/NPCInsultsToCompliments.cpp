#include "Runtime.h"
#include "Version.h"
#include <atomic>
#include <iterator>

namespace reactions {
#include "Catalog.inc"

static_assert(std::size(negative) <= 64*std::size(banks[0].mask));
static_assert(std::atomic<uint32_t>::is_always_lock_free);
static const Bank *findBank(uint32_t voice) {
    size_t first=0, end=std::size(banks);
    while (first < end) {
        size_t mid = first + (end-first)/2;
        if (banks[mid].voice < voice) first=mid+1;
        else end=mid;
    }
    return first < std::size(banks) && banks[first].voice == voice ? &banks[first] : nullptr;
}
// Each history stores the last three accepted phrase IDs, newest first.
// Share a voice's history across reaction categories, including traffic.
static_assert(std::atomic<uint64_t>::is_always_lock_free);
static std::atomic<uint64_t> recent[std::size(banks)]{}, heard{};
constexpr uint64_t lastWasCar = uint64_t{1} << 48;
static bool contains(uint64_t history, uint16_t phrase) {
    return uint16_t(history)==phrase || uint16_t(history>>16)==phrase ||
           uint16_t(history>>32)==phrase;
}
static void remember(std::atomic<uint64_t> &history, uint16_t phrase, bool car) {
    auto old=history.load(std::memory_order_relaxed);
    uint64_t next;
    do {
        next=(uint64_t(uint32_t(old))<<16) | phrase | (car ? lastWasCar : 0);
    } while (!history.compare_exchange_weak(old,next,std::memory_order_relaxed));
}
static int choose(const Bank &bank, unsigned input, Address player, unsigned turn) {
    const auto local=recent[&bank-banks].load(std::memory_order_relaxed);
    const auto global=heard.load(std::memory_order_relaxed);
    const bool preferCar=negative[input].road && !(local & lastWasCar);
    const unsigned general=bank.start+bank.cars;
    // At least four neutral general lines guarantee a choice after three skips.
    // When other voices have used the remaining phrases, relax global recency.
    unsigned candidates[256], count=0;
    int best=-1;
    for (unsigned j=preferCar ? bank.start : general; j<general+bank.other; ++j) {
        if (takes[j].address!=Address::Any && takes[j].address!=player) continue;
        const auto phrase=takes[j].phrase;
        if (contains(local,phrase)) continue;
        // Prefer fresh replies, then the mapped families, then a car-specific
        // compliment within traffic. Other friendly replies remain eligible.
        const bool mapped=(negative[input].preferred & takes[j].pool)!=0;
        const int rank=(!contains(global,phrase) ? 4 : 0) + (mapped ? 2 : 0) + (j<general);
        if (rank<best) continue;
        if (rank>best) { count=0; best=rank; }
        candidates[count++]=j;
    }
    return count ? int(candidates[turn%count]) : -1;
}

// Live request at the variation selector, after the engine resolves the speaker.
// The smaller script-native speech request has a different layout.
constexpr uintptr_t selectorRva=0x02a9cd10;
constexpr uint8_t entryBytes[]={0x41,0x57,0x41,0x56,0x41,0x55,0x41,0x54,0x56,0x57,
                                0x55,0x53,0x48,0x81,0xec,0xe8,0x00,0x00,0x00};
using Selector = bool (*)(void *, uint8_t *);
static void *original{};
template<class T> static T readField(const uint8_t *request, size_t offset) {
    T value;
    std::memcpy(&value,request+offset,sizeof value);
    return value;
}
static void writeField(uint8_t *request, size_t offset, uint32_t value) {
    std::memcpy(request+offset,&value,sizeof value);
}

static std::atomic<uint32_t> enabled{1}, debug{0}, seed{0x59ac311u};
// One snapshot gates free roam and selects the current player's forms of address.
static_assert(std::atomic<Address>::is_always_lock_free);
static std::atomic<Address> audience{Address::Off};
static Address samplePlayer() {
    struct Ped { uint64_t first, second; };
    const auto ped=game::invoke<Ped>(0x6471F11FF69D8A77ULL); // PLAYER_PED_ID
    if (!(ped.first || ped.second) ||
        !game::invoke<bool>(0xD1F0E9882BD42914ULL,ped) || // DOES_ENTITY_EXIST
        !game::invoke<bool>(0x566D8862467FF9E2ULL,ped))   // IS_PED_HUMAN
        return Address::Any;
    game::Call male;
    male.push(ped);
    // An unavailable IS_PED_MALE result must never be interpreted as female.
    if (!male.submit(0x8B7745B99260A055ULL) || !male.ctx.return_count) return Address::Any;
    return (male.ctx.returns[0] & 255) ? Address::Male : Address::Female;
}
enum class Scope { Unknown, Mission, Cutscene, FreeRoam };
static Scope sampleScope() {
    // Only sample on the script fiber. Missing results must never count as false.
    game::Call mission, cutscene;
    if (!mission.submit(0x5649534553544F02ULL) || !mission.ctx.return_count) return Scope::Unknown;
    if (mission.ctx.returns[0] & 255) return Scope::Mission;
    if (!cutscene.submit(0x5729033625EDA6F2ULL /* ANIMSCENE::_IS_CUTSCENE_PLAYING */) ||
        !cutscene.ctx.return_count) return Scope::Unknown;
    return (cutscene.ctx.returns[0] & 255) ? Scope::Cutscene : Scope::FreeRoam;
}
static bool ambientPed(const void *owner) {
    // 1.0.2.1 internal population values 3..5 map to script types 4..6.
    // Mission entities use 6/7 internally. Deny all other and unknown types.
    const auto ped=static_cast<const uint8_t *>(owner);
    if (!ped || readField<uint8_t>(ped,0x30)!=3) return false;
    const auto population=(readField<uint32_t>(ped,0xe8)>>18)&15;
    return population>=3 && population<=5;
}
static uint32_t randomWord() {
    uint32_t x=seed.fetch_add(0x9e3779b9u,std::memory_order_relaxed);
    x^=x>>16; x*=0x7feb352du; x^=x>>15; x*=0x846ca68bu;
    return x^(x>>16);
}
enum Result { Disabled, Special, Missing, Selected, Rejected, Unmatched };
struct Event {
    uint32_t voice, source;
    int input, output;
    uint32_t variation;
    Result result;
};
// Never log, allocate, wait, or call script natives on the speech thread.
static std::atomic_flag busy=ATOMIC_FLAG_INIT;
static Event pending[128];
static unsigned used{};
static std::atomic<uint32_t> dropped{};
static void record(Event e) {
    if (!debug.load(std::memory_order_relaxed)) return;
    if (busy.test_and_set(std::memory_order_acquire)) { ++dropped; return; }
    if (used < std::size(pending)) pending[used++]=e;
    else ++dropped;
    busy.clear(std::memory_order_release);
}
static unsigned drain(Event *dest) {
    if (busy.test_and_set(std::memory_order_acquire)) return 0;
    unsigned n=used;
    std::memcpy(dest,pending,n*sizeof(Event));
    used=0;
    busy.clear(std::memory_order_release);
    return n;
}
static bool selectSpeech(void *owner, uint8_t *r) {
    auto select=reinterpret_cast<Selector>(original);
    const bool active=enabled.load(std::memory_order_relaxed)!=0;
    const auto player=audience.load(std::memory_order_relaxed);
    if (!r || player==Address::Off ||
        (!active && !debug.load(std::memory_order_relaxed))) return select(owner,r);
    const auto voice=readField<uint32_t>(r,0x1f0);
    auto bank=findBank(voice);
    if (!bank || !bank->other || !ambientPed(owner)) return select(owner,r);
    const auto context=readField<uint32_t>(r,0x130);
    // The generated list is sorted by context ID. Match the whole category
    // regardless of the incoming take (including an unset take).
    size_t first=0,end=std::size(negative);
    while (first<end) {
        const auto mid=first+(end-first)/2;
        if (negative[mid].id<context) first=mid+1;
        else end=mid;
    }
    if (first==std::size(negative) || negative[first].id!=context ||
        !(bank->mask[first/64] & (uint64_t{1} << (first%64)))) {
        // Include unclassified NPC lines so missed reactions can be traced by ID.
        bool ok=select(owner,r);
        if (ok && debug.load(std::memory_order_relaxed))
            record({voice,context,-1,-1,readField<uint32_t>(r,0x154),Unmatched});
        return ok;
    }
    const int input=static_cast<int>(first);
    Event e{voice,context,input,-1,0,Disabled};
    if (!active) {
        record(e);
        return select(owner,r);
    }
    // Leave alternate voice, direct audio and pre-bound wave requests alone.
    if (readField<uint32_t>(r,0x118)!=voice || readField<uint64_t>(r,0x138) ||
        readField<uint64_t>(r,0x1d8)) {
        e.result=Special;
    } else {
        e.output=choose(*bank,input,player,randomWord());
        if (e.output<0) e.result=Missing;
        else {
            // Keep routing, listener, priority, volume and timing intact. Supply a
            // real one-based take so the original insult's take is never reused.
            const auto oldTake=readField<uint32_t>(r,0x154);
            e.variation=takes[e.output].number;
            writeField(r,0x130,takes[e.output].id);
            writeField(r,0x154,e.variation);
            if (select(owner,r)) {
                e.result=Selected;
                e.variation=readField<uint32_t>(r,0x154);
                const bool car=e.output<bank->start+bank->cars;
                remember(recent[bank-banks],takes[e.output].phrase,car);
                remember(heard,takes[e.output].phrase,false);
                record(e);
                return true;
            }
            writeField(r,0x130,context);
            writeField(r,0x154,oldTake);
            e.result=Rejected;
        }
    }
    record(e);
    return select(owner,r);
}

static void VISE_CALL keyboard(void *, uint32_t key, int32_t down, uint32_t mods) {
    if (!down || mods!=VISE_KEY_MOD_CTRL) return;
    if (key==VK_F7) enabled.fetch_xor(1);
    if (key==VK_F8) debug.fetch_xor(1);
}

static void notice(const char *message) {
    logLine(message);
    game::invoke<uint32_t>(0x5649534553554231ULL,message,1800);
}
static void run() {
    uint32_t wasOn=1,wasDebug=0;
    Scope previous=Scope::Unknown;
    bool initial=true;
    for (;;) {
        const auto scope=sampleScope();
        const auto player=scope==Scope::FreeRoam ? samplePlayer() : Address::Off;
        const auto lastPlayer=audience.exchange(player,std::memory_order_relaxed);
        if (initial || previous!=scope) {
            switch (scope) {
                case Scope::FreeRoam: logLine("NPC Insults to Compliments scope=free-roam"); break;
                case Scope::Mission: logLine("NPC Insults to Compliments scope=mission"); break;
                case Scope::Cutscene: logLine("NPC Insults to Compliments scope=cutscene"); break;
                case Scope::Unknown: logLine("NPC Insults to Compliments scope=unavailable"); break;
            }
            previous=scope;
            initial=false;
        }
        if (player!=lastPlayer && player!=Address::Off) {
            logLine(player==Address::Male ? "NPC Insults to Compliments player=male" :
                    player==Address::Female ? "NPC Insults to Compliments player=female" :
                    "NPC Insults to Compliments player=unknown (neutral replies only)");
        }
        const auto on=enabled.load(), dbg=debug.load();
        if (on!=wasOn) notice(on?"NPC Insults to Compliments  语音替换已开启":"NPC Insults to Compliments  语音替换已关闭");
        if (dbg!=wasDebug) {
            notice(dbg?"NPC Insults to Compliments  调试已开启":"NPC Insults to Compliments  调试已关闭");
        }
        wasOn=on; wasDebug=dbg;
        Event batch[std::size(pending)];
        unsigned n=drain(batch);
        for (unsigned i=0; dbg && i<n; ++i) {
            const Event &e=batch[i];
            const char *reason[]={"off","special","no-line","selected","rejected","unmatched"};
            const char *from=e.input>=0 ? negative[e.input].name : "-";
            const char *to=e.output>=0 ? takes[e.output].name : "-";
            char line[280];
            std::snprintf(line,sizeof line,"NPC Insults to Compliments %s voice=%08X source=%08X %s target=%08X %s take=%u",
                reason[e.result],e.voice,e.source,from,e.output>=0?takes[e.output].id:0,to,e.variation);
            logLine(line);
        }
        unsigned lost=dropped.exchange(0);
        if (dbg && lost) {
            char msg[96];
            std::snprintf(msg,sizeof msg,"NPC Insults to Compliments debug: %u records dropped",lost);
            logLine(msg);
        }
        scriptWait(0);
    }
}
} // namespace reactions

VISE_PLUGIN_ENTRY(const vise_host_api_v1 *host, vise_plugin_info_v1 *info) {
    reactions::seed.store(GetTickCount());
    auto status=game::start(host,info,"NPC Insults to Compliments",MOD_VERSION,{game::script<reactions::run>},reactions::keyboard);
    if (status!=VISE_OK) return status;
    if (!hookInstall(reinterpret_cast<void *>(game::image.base_address+reactions::selectorRva),
                     reinterpret_cast<void *>(reactions::selectSpeech),&reactions::original,
                     reactions::entryBytes,sizeof reactions::entryBytes)) {
        logLine("NPC Insults to Compliments: incompatible or occupied speech selector. No replacements.");
        return VISE_ERR_NOT_SUPPORTED;
    }
    char msg[192];
    std::snprintf(msg,sizeof msg,"NPC Insults to Compliments " MOD_VERSION " ready | %zu contexts | %zu takes | Ctrl+F7 replacement ON | Ctrl+F8 debug OFF",std::size(reactions::negative),std::size(reactions::takes));
    logLine(msg);
    return VISE_OK;
}
VISE_PLUGIN_SHUTDOWN(const vise_host_api_v1 *) { /* VISE owns hooks and callbacks. */ }
