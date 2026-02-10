package com.gustavo.videoframe.domain.entity;

public record Video(String bucket, String key, String fileName) {

    public Video {
        if (bucket == null || bucket.isBlank()) {
            throw new IllegalArgumentException("Bucket must not be null or blank");
        }
        if (key == null || key.isBlank()) {
            throw new IllegalArgumentException("Key must not be null or blank");
        }
        if (fileName == null || fileName.isBlank()) {
            throw new IllegalArgumentException("FileName must not be null or blank");
        }
    }

    public String baseName() {
        String name = fileName;
        int dotIndex = name.lastIndexOf('.');
        return dotIndex > 0 ? name.substring(0, dotIndex) : name;
    }
}
