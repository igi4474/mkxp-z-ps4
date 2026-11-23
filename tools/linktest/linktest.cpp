// Link test for mkxp-z's PS4 dependencies (not run on hardware; checks symbols resolve).
#include <AL/alc.h>
#include <physfs.h>
#include <SDL.h>
#include <SDL_sound.h>
#include <SDL_ttf.h>
#include <SDL_image.h>
#include <uchardet/uchardet.h>
#include <yaml.h>
#include <ffi.h>
#include <theora/theoradec.h>
#include <vorbis/vorbisfile.h>
#include <pixman.h>
int main(int argc, char** argv) {
	ALCdevice* d = alcOpenDevice(nullptr); alcCloseDevice(d);
	PHYSFS_init(argv[0]); Sound_Init(); TTF_Init(); IMG_Init(IMG_INIT_PNG | IMG_INIT_JPG);
	uchardet_delete(uchardet_new());
	yaml_parser_t y; yaml_parser_initialize(&y);
	ffi_cif cif; ffi_prep_cif(&cif, FFI_DEFAULT_ABI, 0, &ffi_type_void, nullptr);
	th_info ti; th_info_init(&ti);
	OggVorbis_File vf; ov_clear(&vf);
	pixman_image_unref(pixman_image_create_solid_fill(nullptr));
	return 0;
}
