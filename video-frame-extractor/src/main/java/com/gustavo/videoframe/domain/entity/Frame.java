package com.gustavo.videoframe.domain.entity;

import java.nio.file.Path;

public record Frame(String name, Path path) {

    public Frame {
        if (name == null || name.isBlank()) {
            throw new IllegalArgumentException("Frame name must not be null or blank");
        }
        if (path == null) {
            throw new IllegalArgumentException("Frame path must not be null");
        }
    }
}
