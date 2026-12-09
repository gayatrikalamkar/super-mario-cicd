package com.mario;

import static org.junit.jupiter.api.Assertions.assertTrue;

import org.junit.jupiter.api.Test;

class AppTest {

    @Test
    void bannerMentionsMario() {
        assertTrue(App.banner().contains("Mario"));
    }
}
/**EOF */