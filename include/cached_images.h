#ifndef CACHED_IMAGES_H
#define CACHED_IMAGES_H

// Redraws the current image (after something covered it) and sleeps.
void show_last_image(void);
void show_last_image_and_sleep(void);
#ifdef TRMNL_X_LOCAL_MENU_ONLY
void browse_cached_image_and_sleep(int offset);
#endif

#endif // CACHED_IMAGES_H
