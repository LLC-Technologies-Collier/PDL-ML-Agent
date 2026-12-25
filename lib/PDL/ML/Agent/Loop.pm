package PDL::ML::Agent::Loop;

use 5.016;
use strict;
use warnings;
use Carp qw(croak);
use Time::HiRes qw(time);
use JSON::PP qw(encode_json);
use PDL::ML::Agent::Context;
use PDL::ML::Agent::ToolRegistry;

our $VERSION = '0.002';

sub new {
    my ($class, %args) = @_;
    croak 'provider coderef or object required' unless defined $args{provider};
    return bless {
        provider  => $args{provider},
        tools     => $args{tools}     // PDL::ML::Agent::ToolRegistry->new,
        context   => $args{context}   // PDL::ML::Agent::Context->new,
        trace     => $args{trace},
        max_steps => $args{max_steps} // 12,
    }, $class;
}

sub run {
    my ($self, $prompt) = @_;
    $self->{context}->append({ role => 'user', content => $prompt });

    my $schemas = $self->{tools}->schemas;
    for my $step (1 .. $self->{max_steps}) {
        my $t0   = time();
        my ($resp, $err);
        {
            local $@;
            $resp = eval {
                ref($self->{provider}) eq 'CODE'
                    ? $self->{provider}->($self->{context}->messages, $schemas)
                    : $self->{provider}->chat($self->{context}->messages, tools => $schemas);
            };
            $err = $@;
        }
        my $dt = time() - $t0;
        if ($err) {
            $self->{trace}->record(step => $step, latency_s => $dt, error => '' . $err)
                if $self->{trace};
            croak $err;
        }

        $self->{trace}->record(
            step       => $step,
            latency_s  => $dt,
            tool_calls => scalar(@{ $resp->{tool_calls} // [] }),
        ) if $self->{trace};

        my $calls = $resp->{tool_calls};
        if (!$calls || !@$calls) {
            my $answer = $resp->{text} // '';
            $self->{context}->append({ role => 'assistant', content => $answer });
            return { status => 'completed', steps => $step, text => $answer };
        }

        $self->{context}->append({ role => 'assistant', content => $resp->{text} // '', tool_calls => $calls });
        for my $call (@$calls) {
            my $res = $self->{tools}->execute($call->{name}, $call->{arguments}, $self->{context});
            $self->{context}->append({
                role         => 'tool',
                tool_call_id => $call->{id} // $call->{name},
                name         => $call->{name},
                content      => encode_json($res),
            });
        }
    }

    return { status => 'max_steps_exceeded', steps => $self->{max_steps}, text => '' };
}

1;

__END__

=head1 NAME

PDL::ML::Agent::Loop - Run a model and its tools until it gives an answer

=head1 METHODS

=head2 new

=for ref

Make a loop from a model, tools, and a conversation.

=for usage

    my $loop = PDL::ML::Agent::Loop->new(
        provider  => sub { my ($messages, $schemas) = @_; return { text => 'Hi' } },
        tools     => $registry,
        context   => $context,
        trace     => $trace,
        max_steps => 12,
    );

C<provider> is required. It is a coderef as above, or an object with a
C<chat($messages, tools =E<gt> $schemas)> method. It returns a hashref with C<text>,
C<tool_calls>, or both. A tool call is a hashref with C<name>, C<arguments>, and
optionally C<id>.

C<tools> is a L<PDL::ML::Agent::ToolRegistry>, C<context> a
L<PDL::ML::Agent::Context>, and C<trace> a L<PDL::ML::Agent::Trace>. The first two
are empty by default, and there is no trace.

=head2 run

=for ref

Send a prompt, run the tools the model asks for, and return its answer.

=for usage

    my $result = $loop->run('Compute 2 + 2');

Returns a hashref with C<status>, C<steps>, and C<text>. The status is
C<completed>, or C<max_steps_exceeded> if the model still asked for tools after
C<max_steps> turns. Dies if the provider does.

=head1 COPYRIGHT AND LICENSE

Copyright (c) 2026 by Google LLC. Same terms as Perl itself.

=cut
