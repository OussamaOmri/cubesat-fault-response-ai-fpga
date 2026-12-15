CC ?= gcc
CFLAGS = -std=c11 -O2 -Wall -Wextra -Wpedantic
PY ?= $(HOME)/brainvenv/bin/python
OUT = ../ml/out

test_features: test_features.c features.c model_gbt.c features.h model_gbt.h
	$(CC) $(CFLAGS) -o $@ test_features.c features.c model_gbt.c -lm

test_frame: test_frame.c frame.c assess_map.c frame.h assess_map.h
	$(CC) $(CFLAGS) -o $@ test_frame.c frame.c assess_map.c

make_frames: make_frames.c frame.c assess_map.c frame.h assess_map.h model_gbt.h
	$(CC) $(CFLAGS) -o $@ make_frames.c frame.c assess_map.c

test: test_features test_frame
	./test_frame
	python3 ../ml/check_c_equiv.py

clean:
	rm -f test_features test_frame make_frames
