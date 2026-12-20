import java.time.LocalDateTime;
import java.time.ZoneId;
import systems.neolabs.neorecall.wear.protocol.AccessoryCalendar;

class AccessoryCalendarCheck {
    private static final ZoneId BERLIN = ZoneId.of("Europe/Berlin");

    private static long at(String time) {
        return LocalDateTime.parse(time).atZone(BERLIN).toInstant().toEpochMilli();
    }

    private static void check(String now, String due, boolean tomorrow) {
        if (AccessoryCalendar.isTomorrow(at(due), at(now), BERLIN) != tomorrow) {
            throw new AssertionError(now + " versus " + due);
        }
    }

    public static void main(String[] args) {
        check("2026-03-28T23:45", "2026-03-29T18:00", true);
        check("2026-03-28T23:45", "2026-03-30T00:15", false);
        check("2026-10-25T00:15", "2026-10-26T08:00", true);
        check("2026-10-25T00:15", "2026-10-25T23:45", false);
        check("2026-12-31T23:45", "2027-01-01T10:00", true);
    }
}
