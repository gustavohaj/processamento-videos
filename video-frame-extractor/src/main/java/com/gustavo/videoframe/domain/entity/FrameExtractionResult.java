package com.gustavo.videoframe.domain.entity;

import java.nio.file.Path;
import java.util.List;

public record FrameExtractionResult(List<Frame> frames, Path zipPath) {

    public FrameExtractionResult {
        if (frames == null || frames.isEmpty()) {
            throw new IllegalArgumentException("Frames must not be null or empty");
        }
        if (zipPath == null) {
            throw new IllegalArgumentException("Zip path must not be null");
        }
    }

    public int frameCount() {
        return frames.size();
    }
}
