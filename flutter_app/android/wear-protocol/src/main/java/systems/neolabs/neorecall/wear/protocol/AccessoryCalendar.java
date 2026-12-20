package systems.neolabs.neorecall.wear.protocol;

import java.time.Instant;
import java.time.ZoneId;

/** Calendar dates shared by Android widgets and Wear OS, not elapsed 24-hour spans. */
public final class AccessoryCalendar {
    private AccessoryCalendar() {}

    public static boolean isTomorrow(long dueMillis, long nowMillis, ZoneId zone) {
        return Instant.ofEpochMilli(dueMillis).atZone(zone).toLocalDate()
                .equals(Instant.ofEpochMilli(nowMillis).atZone(zone).toLocalDate().plusDays(1));
    }
}
