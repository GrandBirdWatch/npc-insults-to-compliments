#include "Runtime.h"
#include "SpeechSelector.h"
#include "Version.h"

// VISE's file watcher replaces a generation when a source changes. Deleting
// its source alone leaves the active generation and its hook in the game.
VISE_PLUGIN_ENTRY(const vise_host_api_v1 *host, vise_plugin_info_v1 *info) {
    if (!vise_host_compatible(host))
        return VISE_ERR_ABI_MISMATCH;
    if (!info || !host->target_image || !host->log)
        return VISE_ERR_INVALID_ARG;

    vise_target_image_info_v1 image{};
    image.size = sizeof image;
    if (host->target_image(host->ctx, &image) != VISE_OK || !image.base_address ||
        !game::supportedImage(image.coff_timestamp, image.image_size))
        return VISE_ERR_NOT_SUPPORTED;

    uint8_t bytes[sizeof reactions::entryBytes];
    SIZE_T count{};
    auto selector = reinterpret_cast<const void *>(image.base_address + reactions::selectorRva);
    if (!ReadProcessMemory(GetCurrentProcess(), selector, bytes, sizeof bytes, &count) ||
        count != sizeof bytes || std::memcmp(bytes, reactions::entryBytes, sizeof bytes))
        return VISE_ERR_UNAVAILABLE;

    *info = {sizeof(*info), VISE_ABI_MAJOR, VISE_ABI_MINOR, game::view("NPC Insults to Compliments"),
             game::view(MOD_VERSION), game::view("gta6mod")};
    host->log(host->ctx, VISE_LOG_INFO,
              game::view("NPC Insults to Compliments " MOD_VERSION " stopped | stock selector restored"));
    return VISE_OK;
}
