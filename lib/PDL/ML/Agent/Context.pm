package PDL::ML::Agent::Context;

use 5.016;
use strict;
use warnings;
use JSON::PP qw(encode_json decode_json);

our $VERSION = '0.002';

sub new {
    my ($class, %args) = @_;
    return bless {
        messages        => [],
        max_chars       => $args{max_chars} // 64000,
        transcript_path => $args{transcript_path},
    }, $class;
}

sub append {
    my ($self, $msg) = @_;
    push @{ $self->{messages} }, $msg;
    if ($self->{transcript_path}) {
        if (open my $fh, '>>:raw', $self->{transcript_path}) {
            print {$fh} encode_json($msg) . "\n";
            close $fh;
        }
    }
    $self->compact_if_needed;
    return $self;
}

sub messages { $_[0]->{messages} }

sub _approx_chars {
    my ($self) = @_;
    my $n = 0;
    for my $m (@{ $self->{messages} }) {
        $n += length($m->{content} // '');
        $n += length(encode_json($m->{tool_calls})) if ref($m->{tool_calls}) eq 'ARRAY';
    }
    return $n;
}

sub compact_if_needed {
    my ($self) = @_;
    my $msgs = $self->{messages};
    while (@$msgs > 2 && $self->_approx_chars > $self->{max_chars}) {
        # Preserve system prompt at index 0 if present
        my $drop_idx = (($msgs->[0]{role} // '') eq 'system') ? 1 : 0;
        my $dropped  = splice(@$msgs, $drop_idx, 1);
        # Never leave orphaned tool results after dropping an assistant tool_calls turn
        if (($dropped->{role} // '') eq 'assistant' && ref($dropped->{tool_calls}) eq 'ARRAY') {
            while ($drop_idx < @$msgs && ($msgs->[$drop_idx]{role} // '') eq 'tool') {
                splice(@$msgs, $drop_idx, 1);
            }
        }
    }
    return 1;
}

1;

__END__

=head1 NAME

PDL::ML::Agent::Context - Conversation history with a size limit

=head1 DESCRIPTION

Keeps the messages of a conversation, and drops the oldest ones when they become
too long for the model.

=head1 METHODS

=head2 new

=for ref

Make an empty conversation.

=for usage

    my $context = PDL::ML::Agent::Context->new(
        max_chars       => 64000,
        transcript_path => 'transcript.jsonl',
    );

C<max_chars> is the size limit, 64000 characters by default. With
C<transcript_path>, every message is also added to that file as a line of JSON.

=head2 append

=for ref

Add a message, then drop old ones if the limit is passed.

=for usage

    $context->append({ role => 'system', content => 'You are helpful.' });

Returns the object.

=head2 messages

=for ref

Return the messages as an arrayref.

=for usage

    my $messages = $context->messages;

=head2 compact_if_needed

=for ref

Drop the oldest messages until the limit is met.

=for usage

    $context->compact_if_needed;

L</append> calls this. A system message at the start is kept, and so are the
last two messages. The tool results that belong to a dropped message are dropped
with it.

=head1 COPYRIGHT AND LICENSE

Copyright (c) 2026 by Google LLC. Same terms as Perl itself.

=cut
