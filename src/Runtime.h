#pragma once
#include <windows.h>
#include <vise.h>
#include <cstdint>
#include <cstring>
#include <type_traits>
#include <cstdio>
#include <initializer_list>

namespace game {
inline const vise_host_api_v1 *host{};

// Each invocation owns its cells. A detour can enter a second native while
// the first one is still on the stack.
struct Call {
    vise_native_ctx_v1 ctx{};
    bool overflow{};

    template<class T> void push(T value) {
        static_assert(std::is_trivially_copyable_v<T> && sizeof(T) <= 16);
        constexpr unsigned cells = (sizeof(T) + 7) / 8;
        if (ctx.arg_count + cells > VISE_NATIVE_MAX_ARGS) {
            overflow = true;
            return;
        }
        std::memcpy(ctx.args + ctx.arg_count, &value, sizeof value);
        ctx.arg_count += cells;
    }
    bool submit(uint64_t hash) {
        ctx.size = sizeof ctx;
        return !overflow && host && host->invoke_native(host->ctx, hash, &ctx) == VISE_OK;
    }
    template<class R> R run(uint64_t hash) {
        const bool ok = submit(hash);
        if constexpr (!std::is_void_v<R>) {
            static_assert(sizeof(R) <= sizeof ctx.returns && std::is_trivially_copyable_v<R>);
            if (!ok || ctx.return_count * sizeof(uint64_t) < sizeof(R))
                return {};
            if constexpr (std::is_same_v<R, bool>)
                return (ctx.returns[0] & 255) != 0;
            R result{};
            std::memcpy(&result, ctx.returns, sizeof result);
            return result;
        }
    }
};
template<class R, class... Args> R invoke(uint64_t hash, Args... args) {
    Call call;
    (call.push(args), ...);
    return call.run<R>(hash);
}

inline vise_target_image_info_v1 image{};
inline vise_str_view_t view(const char *s) { return {s, std::strlen(s)}; }

// Exact mapped sizes for GTA VI 1.0.2.1 under VODKA, native LMB and Tequila Native PC.
inline constexpr bool supportedImage(uint32_t timestamp, uint64_t size) {
    return timestamp == 0x6AF783D4u &&
           (size == 0x0B06D000u || size == 0x0B545000u || size == 0x0B073000u);
}

inline bool available(const char *feature) {
    int32_t present{};
    return host->query_capability(host->ctx, view(feature), &present) == VISE_OK && present;
}

template<void (*run)()> void VISE_CALL script(void *) { run(); }

inline vise_status_t start(const vise_host_api_v1 *api, vise_plugin_info_v1 *info,
                           const char *name, const char *version,
                           std::initializer_list<vise_script_fn> scripts,
                           vise_key_fn keyboard = nullptr, bool needsHooks = true) {
    if (!vise_host_compatible(api))
        return VISE_ERR_ABI_MISMATCH;
    if (!info || !api->query_capability || !api->target_image || !api->register_script ||
        !api->script_wait || !api->is_menu_open || !api->invoke_native || !api->log)
        return VISE_ERR_INVALID_ARG;
    host = api;
    *info = {sizeof(*info), VISE_ABI_MAJOR, VISE_ABI_MINOR, view(name), view(version), view("gta6mod")};
    if (!available("fibers") || !available("natives") ||
        (needsHooks && (!api->register_hook || !api->unregister_hook || !available("hooks"))) ||
        (keyboard && (!api->register_key || !available("keyboard"))))
        return VISE_ERR_NOT_SUPPORTED;
    image.size = sizeof image;
    if (api->target_image(api->ctx, &image) != VISE_OK || !image.base_address ||
        !supportedImage(image.coff_timestamp, image.image_size))
        return VISE_ERR_NOT_SUPPORTED;

    // VISE owns registrations, including rollback on a failed init.
    vise_handle_t handle{};
    for (auto run : scripts) {
        auto status = api->register_script(api->ctx, run, nullptr, &handle);
        if (status != VISE_OK)
            return status;
    }
    return keyboard ? api->register_key(api->ctx, keyboard, nullptr, &handle) : VISE_OK;
}
} // namespace game

inline void logLine(const char *message) {
    if (game::host)
        game::host->log(game::host->ctx, VISE_LOG_INFO, game::view(message));
}
inline void scriptWait(unsigned ms) {
    game::host->script_wait(game::host->ctx, ms);
}
// Call sites use positive tokens to roll back a partially installed group.
// Keep the full VISE handle (including its generation) for each token.
namespace game {
inline vise_handle_t hooks[96]{};
}
inline int hookInstall(void *target, void *detour, void **original,
                       const void *expected, size_t length) {
    const auto rva = uintptr_t(target) - game::image.base_address;
    if (rva >= game::image.image_size || !length || length > VISE_HOOK_MAX_EXPECTED_BYTES ||
        length > game::image.image_size - rva)
        return 0;
    vise_hook_desc_v1 desc{sizeof desc, 0, rva, detour, original, static_cast<const uint8_t *>(expected), uint32_t(length), 0};
    int token = 0;
    for (auto &handle : game::hooks) {
        ++token;
        if (vise_handle_valid(handle))
            continue;
        auto status = game::host->register_hook(game::host->ctx, &desc, &handle);
        if (status == VISE_OK)
            return token;
        char msg[100];
        snprintf(msg, sizeof msg, "VISE hook +0x%llx: %s", (unsigned long long)rva, vise_status_name(status));
        logLine(msg);
        return 0;
    }
    return 0;
}
