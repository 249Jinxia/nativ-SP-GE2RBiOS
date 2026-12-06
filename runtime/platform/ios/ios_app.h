/* The iOS host: the launcher shown before the game, and the system keyboard for the game's IME dialog. */
#ifndef NATIV_IOS_APP_H
#define NATIV_IOS_APP_H
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
int nativ_ios_float32_filtering(void);
/* shows the launcher and returns once the player pressed Play: the working directory is the game's data folder,
 * stderr goes to session.log there, launch.txt's settings are in the environment and argc/argv are the game's */
void nativ_ios_start(int *argc, char ***argv);
/* the IME dialog (imedlg.h): an alert with a text field; 0 when it could not be shown yet (try the next frame) */
int nativ_ios_ime_show(const char *title, const char *text, uint32_t max_chars);
void nativ_ios_ime_hide(void);
#ifdef __cplusplus
}
#endif
#endif
