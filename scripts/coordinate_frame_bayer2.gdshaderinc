float bayer2(vec2 pixel) {
	float x = mod(floor(pixel.x), 2.0);
	float y = mod(floor(pixel.y), 2.0);
	return 2.0 * x + 3.0 * y - 4.0 * x * y;
}

float bayer2_threshold(vec2 pixel) {
	return (bayer2(pixel) + 0.5) / 4.0;
}
