package PDL::ML::Agent::Trace;

use 5.016;
use strict;
use warnings;
use JSON::PP qw(encode_json);

our $VERSION = '0.002';

sub new {
    my ($class, %args) = @_;
    return bless {
        path   => $args{path},
        events => [],
    }, $class;
}

sub record {
    my ($self, %ev) = @_;
    $ev{ts} //= time();
    push @{ $self->{events} }, \%ev;
    if ($self->{path}) {
        if (open my $fh, '>>:raw', $self->{path}) {
            print {$fh} encode_json(\%ev) . "\n";
            close $fh;
        }
    }
    return 1;
}

sub events { $_[0]->{events} }

1;

__END__

=head1 NAME

PDL::ML::Agent::Trace - Record of what an agent did

=head1 METHODS

=head2 new

=for ref

Start an empty record.

=for usage

    my $trace = PDL::ML::Agent::Trace->new(path => 'trace.jsonl');

With C<path>, every event is also added to that file as a line of JSON.

=head2 record

=for ref

Add an event.

=for usage

    $trace->record(step => 1, latency_s => 0.5);

Takes any keys and values. The time is added as C<ts> if it is not given.

=head2 events

=for ref

Return the events as an arrayref of hashrefs.

=for usage

    my $events = $trace->events;

=head1 COPYRIGHT AND LICENSE

Copyright (c) 2026 by Google LLC. Same terms as Perl itself.

=cut
