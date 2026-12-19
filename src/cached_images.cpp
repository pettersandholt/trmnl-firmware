#include "cached_images.h"

#include <Preferences.h>
#include <bl.h>
#include <config.h>
#include <cstdlib>
#include <cstring>
#include <display.h>
#include <filesystem.h>
#include <globals.h>
#include <sleep_session.h>
#include <trmnl_log.h>

#include "displayed_image.h"

void show_last_image(void) {
  int file_size = 0;
  String curPath = preferences.getString(PREFERENCES_CURRENT_PATH_KEY, "");
  const char *file = curPath.c_str();
#ifdef TRMNL_X_LOCAL_MENU_ONLY
  // A BMP-only cache has no named playlist entry. Restore its file under the
  // original screen identity retained across the menu, so a timer wake can skip it.
  if (curPath.isEmpty() && filesystem_file_exists("/current.bmp")) {
    file = "/current.bmp";
    curPath = DisplayedImage::get();
  }
#endif
  if (!curPath.isEmpty()) {
    uint8_t *buf = display_read_file(file, &file_size);
    if (buf && file_size > 0 && display_show_image(buf, file_size, true)) {
      DisplayedImage::remember(curPath.c_str());
    }
    free(buf);
  }
}

void show_last_image_and_sleep(void) {
  show_last_image();
  goToSleep();
}

#ifdef TRMNL_X_LOCAL_MENU_ONLY
static bool show_cached_image_by_offset(int offset) {
  constexpr int MAX_CACHED_IMAGES = 30;
  const String order = preferences.getString(PREFERENCES_PLAYLIST_ORDER_KEY, "");
  char images[MAX_CACHED_IMAGES][36];
  int count = 0;
  for (int start = 0; start < (int)order.length() && count < MAX_CACHED_IMAGES;) {
    int end = order.indexOf('|', start);
    if (end < 0) end = order.length();
    const String path = order.substring(start, end);
    if (!path.isEmpty() && filesystem_file_exists(path.c_str())) {
      path.toCharArray(images[count], sizeof(images[count]));
      ++count;
    }
    start = end + 1;
  }

  String path;
  if (count == 0) {
    path = preferences.getString(offset > 0 ? PREFERENCES_CURRENT_PATH_KEY : PREFERENCES_LAST_PATH_KEY, "");
  } else {
    String browse = preferences.getString(PREFERENCES_BROWSE_PATH_KEY, "");
    if (browse.isEmpty()) {
      browse = preferences.getString(PREFERENCES_LAST_PATH_KEY, "");
      if (browse.isEmpty()) browse = preferences.getString(PREFERENCES_CURRENT_PATH_KEY, "");
    }
    int index = 0;
    while (index < count - 1 && browse != images[index]) ++index;
    path = images[(index + offset + count) % count];
  }
  if (path.isEmpty()) return false;

  int size = 0;
  uint8_t *image = display_read_file(path.c_str(), &size);
  const bool displayed = image && size > 0 && display_show_image(image, size, true);
  free(image);
  if (!displayed) return false;
  Log_info("Showing cached screen %s", path.c_str());
  preferences.putString(PREFERENCES_BROWSE_PATH_KEY, path);
  DisplayedImage::remember(path.c_str());
  return true;
}

void browse_cached_image_and_sleep(int offset) {
  if (!show_cached_image_by_offset(offset)) show_last_image();
  goToSleepKeepingTimer();
}
#endif
