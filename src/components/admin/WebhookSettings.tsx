import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Badge } from '@/components/ui/badge';
import { CalendarClock, BedDouble, Plane, Hotel, Globe, Mail } from 'lucide-react';

/**
 * Channel & OTA integrations — coming soon.
 *
 * Resorts live and die by their channel mix: Booking.com, Agoda, Airbnb and
 * Trip.com, usually pushed through a channel manager (Sirvoy, Cloudbeds).
 * The Sirvoy webhook implementation exists but is parked in
 * `supabase/disabled/` until it has proper signature verification — see
 * supabase/disabled/README.md. Nothing on this screen is live; it exists so
 * you can see what's coming and tell us what to switch on first.
 */

const CHANNELS = [
  { name: 'Booking.com', via: 'via channel manager (Sirvoy / Cloudbeds)', icon: BedDouble },
  { name: 'Agoda', via: 'via channel manager (Sirvoy / Cloudbeds)', icon: Hotel },
  { name: 'Airbnb', via: 'via channel manager (Sirvoy / Cloudbeds)', icon: Globe },
  { name: 'Trip.com', via: 'via channel manager (Sirvoy / Cloudbeds)', icon: Plane },
] as const;

const WebhookSettings = () => {
  return (
    <Card className="bg-card border-border">
      <CardHeader className="pb-3">
        <CardTitle className="font-display text-base flex items-center gap-2">
          <CalendarClock className="w-4 h-4" />
          Channel &amp; OTA Connections
          <Badge variant="outline" className="ml-1 text-[10px] uppercase tracking-widest text-muted-foreground">
            Coming soon
          </Badge>
        </CardTitle>
      </CardHeader>
      <CardContent className="space-y-4">
        <p className="font-body text-xs text-muted-foreground leading-relaxed">
          Two-way sync with the channels your guests book through — reservations, changes,
          cancellations and modifications flow straight into the reservations board, and availability
          flows back out so you never overbook. Nothing here is active yet; this is the roadmap.
        </p>

        <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
          {CHANNELS.map(({ name, via, icon: Icon }) => (
            <div
              key={name}
              className="flex items-center gap-3 rounded-md border border-border/60 bg-muted/30 px-3 py-2.5 opacity-80"
            >
              <Icon className="w-4 h-4 text-muted-foreground shrink-0" />
              <div className="min-w-0">
                <p className="font-body text-sm text-foreground leading-tight">{name}</p>
                <p className="font-body text-[10px] text-muted-foreground leading-tight mt-0.5">{via}</p>
              </div>
              <Badge variant="outline" className="ml-auto text-[9px] uppercase tracking-wider text-muted-foreground shrink-0">
                Planned
              </Badge>
            </div>
          ))}
        </div>

        <div className="border-t border-border pt-3 space-y-2">
          <p className="font-body text-xs font-medium text-foreground">How it will work</p>
          <ol className="font-body text-xs text-muted-foreground space-y-1 list-decimal list-inside">
            <li>Connect your channel manager (Sirvoy or Cloudbeds) with an API key or webhook secret</li>
            <li>Bookings from Booking.com, Agoda, Airbnb and Trip.com appear on the board automatically</li>
            <li>Changes and cancellations update the same reservation — no double entry</li>
            <li>A direct webhook remains available for custom PMS setups</li>
          </ol>
        </div>

        <a
          href="mailto:agent@merqato.digital?subject=KAPWA%20—%20channel%20manager%20integration"
          className="inline-flex items-center gap-1.5 font-body text-xs text-primary hover:underline"
        >
          <Mail className="w-3.5 h-3.5" />
          Tell us which channel matters most to you
        </a>
      </CardContent>
    </Card>
  );
};

export default WebhookSettings;
