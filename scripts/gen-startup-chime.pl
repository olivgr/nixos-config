#!/usr/bin/env perl
# Generates an original, dreamy Eno-inspired startup chime (stereo 44.1k WAV).
# Warm suspended chord, slow blooming glass tones and a long, soft tail.
# Usage: gen-startup-chime.pl OUTPUT.wav
use strict;
use warnings;

my $out = $ARGV[0] or die "usage: $0 OUTPUT.wav\n";
my $sr  = 44100;
my $dur = 7.0;
my $n   = int($dur * $sr);
my $pi  = 4 * atan2(1, 1);

my @L = (0.0) x $n;
my @R = (0.0) x $n;

sub pan_gains {
    my ($pan) = @_;
    my $a = ($pan + 1) * $pi / 4;
    return (cos($a), sin($a));
}

# Slow-blooming, glassy tone. Almost pure sine with only a whisper of upper
# partials and slow stereo drift, so it feels like light rather than a bell.
sub glass {
    my ($t0, $freq, $amp, $pan, $attack, $decay, $len, $bright) = @_;
    my $start = int($t0 * $sr);
    my $count = int($len * $sr);
    for my $i (0 .. $count - 1) {
        my $t = $i / $sr;
        my $a = 1.0 - exp(-$t / $attack);
        my $env = $a * $a * exp(-$t / $decay);
        my $drift = 1.0 + 0.0007 * sin(2 * $pi * 0.11 * $t + $pan * 2.1);
        my $ph = 2 * $pi * $freq * $drift * $t;
        my $v = sin($ph)
              + 0.42 * sin($ph * 1.0009 + 0.6)  # very slow beat
              + 0.10 * $bright * sin(2 * $ph + 0.3)
              + 0.025 * $bright * sin(3 * $ph + 1.1)
              + 0.008 * $bright * sin(4 * $ph + 0.4);
        $v *= 1.0 + 0.06 * sin(2 * $pi * 0.19 * $t + $pan);
        my $p = $pan + 0.16 * sin(2 * $pi * 0.061 * $t + $pan);
        my ($gl, $gr) = pan_gains($p);
        my $s = $amp * $env * $v / 1.65;
        my $idx = $start + $i;
        next if $idx < 0 || $idx >= $n;
        $L[$idx] += $s * $gl;
        $R[$idx] += $s * $gr;
    }
}

# Warm, slowly breathing chord voice made of gently detuned sines.
sub pad {
    my ($t0, $freq, $amp, $pan, $attack, $decay, $len) = @_;
    my $start = int($t0 * $sr);
    my $count = int($len * $sr);
    for my $i (0 .. $count - 1) {
        my $t = $i / $sr;
        my $a = 1.0 - exp(-$t / $attack);
        my $env = $a * $a * exp(-$t / $decay);
        my $v = sin(2 * $pi * $freq * $t)
              + 0.55 * sin(2 * $pi * ($freq * 1.0031) * $t + 0.7)
              + 0.55 * sin(2 * $pi * ($freq * 0.9969) * $t + 2.0)
              + 0.30 * sin(2 * $pi * ($freq * 1.0062) * $t + 1.1)
              + 0.30 * sin(2 * $pi * ($freq * 0.9938) * $t + 2.7)
              + 0.06 * sin(2 * $pi * 2 * $freq * $t + 0.5);
        # Slow, unpitched breathing so the chord never feels static/organ-like.
        $v *= 1.0 + 0.13 * sin(2 * $pi * 0.073 * $t + $freq * 0.01)
                  + 0.06 * sin(2 * $pi * 0.041 * $t + $pan * 2.0);
        my $p = $pan + 0.12 * sin(2 * $pi * 0.047 * $t + $freq * 0.003);
        my ($gl, $gr) = pan_gains($p);
        my $s = $amp * $env * $v / 2.8;
        my $idx = $start + $i;
        next if $idx < 0 || $idx >= $n;
        $L[$idx] += $s * $gl;
        $R[$idx] += $s * $gr;
    }
}

# Faint high sine shimmer, like a distant glint in the reverb.
sub shimmer {
    my ($t0, $freq, $amp, $pan, $attack, $decay, $len) = @_;
    my ($gl, $gr) = pan_gains($pan);
    my $start = int($t0 * $sr);
    my $count = int($len * $sr);
    for my $i (0 .. $count - 1) {
        my $t = $i / $sr;
        my $a = 1.0 - exp(-$t / $attack);
        my $env = $a * $a * exp(-$t / $decay);
        my $v = sin(2 * $pi * $freq * $t)
              + 0.55 * sin(2 * $pi * ($freq * 1.0022) * $t + 1.0)
              + 0.12 * sin(2 * $pi * ($freq * 0.5) * $t + 0.5);
        $v *= 1.0 + 0.35 * sin(2 * $pi * 0.27 * $t + $pan);
        my $s = $amp * $env * $v / 1.7;
        my $idx = $start + $i;
        next if $idx < 0 || $idx >= $n;
        $L[$idx] += $s * $gl;
        $R[$idx] += $s * $gr;
    }
}

# Warm C-add9 bed, entering as a slow swell.
pad(0.00,  65.41, 0.090,  0.00, 1.00, 3.80, 5.8);  # C2 (sub warmth)
pad(0.10, 130.81, 0.200, -0.15, 0.90, 3.20, 5.3);  # C3
pad(0.25, 196.00, 0.140,  0.20, 1.00, 3.00, 5.0);  # G3
pad(0.45, 293.66, 0.090, -0.25, 1.10, 2.70, 4.6);  # D4 (add9)
pad(0.65, 329.63, 0.070,  0.25, 1.20, 2.50, 4.3);  # E4

# Overlapping glassy blooms; not a melody, just slowly opening intervals.
glass(0.55, 587.33, 0.150,  0.28, 0.45, 3.20, 4.5, 0.65); # D5
glass(1.15, 392.00, 0.180, -0.30, 0.50, 3.10, 4.3, 0.55); # G4
glass(1.85, 659.25, 0.130,  0.16, 0.55, 2.90, 4.1, 0.60); # E5
glass(2.55, 523.25, 0.140, -0.12, 0.60, 2.80, 4.0, 0.55); # C5
glass(3.25, 783.99, 0.070,  0.34, 0.70, 2.50, 3.6, 0.55); # G5
glass(3.90, 440.00, 0.075, -0.36, 0.80, 2.30, 3.2, 0.50); # A4

# Very quiet high glints.
shimmer(2.20, 1046.50, 0.032,  0.40, 0.90, 2.20, 3.7); # C6
shimmer(3.10, 1567.98, 0.015, -0.40, 1.00, 2.00, 3.2); # G6
shimmer(4.00, 1174.66, 0.018,  0.20, 1.10, 1.80, 2.8); # D6

# Gently roll off the top end so nothing feels bright or brassy.
my $lp_a = exp(-2 * $pi * 4200 / $sr);
my ($lpL, $lpR) = (0.0, 0.0);
for my $i (0 .. $n - 1) {
    $lpL = (1 - $lp_a) * $L[$i] + $lp_a * $lpL;
    $lpR = (1 - $lp_a) * $R[$i] + $lp_a * $lpR;
    $L[$i] = $lpL;
    $R[$i] = $lpR;
}

# Dark, lush stereo reverb (Freeverb-style comb/allpass banks).
sub reverb_channel {
    my ($in, $spread) = @_;
    my @out = (0.0) x $n;
    my @comb_len = map { $_ + $spread } (1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617);
    my @comb_buf = map { [ (0.0) x $_ ] } @comb_len;
    my @comb_pos = (0) x scalar(@comb_len);
    my @comb_lp  = (0.0) x scalar(@comb_len);
    my @ap_len = map { $_ + $spread } (556, 441, 341, 225);
    my @ap_buf = map { [ (0.0) x $_ ] } @ap_len;
    my @ap_pos = (0) x scalar(@ap_len);
    my $feedback = 0.89;
    my $damp = 0.48;

    for my $i (0 .. $n - 1) {
        my $x = $in->[$i];
        my $sum = 0.0;
        for my $c (0 .. $#comb_len) {
            my $buf = $comb_buf[$c];
            my $p = $comb_pos[$c];
            my $o = $buf->[$p];
            $comb_lp[$c] = $o * (1.0 - $damp) + $comb_lp[$c] * $damp;
            $buf->[$p] = $x * 0.10 + $comb_lp[$c] * $feedback;
            $p++;
            $p = 0 if $p >= @$buf;
            $comb_pos[$c] = $p;
            $sum += $o;
        }
        $sum /= scalar(@comb_len);
        for my $a (0 .. $#ap_len) {
            my $buf = $ap_buf[$a];
            my $p = $ap_pos[$a];
            my $bo = $buf->[$p];
            my $y = -$sum + $bo;
            $buf->[$p] = $sum + $bo * 0.5;
            $p++;
            $p = 0 if $p >= @$buf;
            $ap_pos[$a] = $p;
            $sum = $y;
        }
        $out[$i] = $sum;
    }
    return \@out;
}

my $wetL = reverb_channel(\@L, 0);
my $wetR = reverb_channel(\@R, 23);

# Blend in plenty of soft reverb, balanced by RMS.
my ($dry_sq, $wet_sq) = (0.0, 0.0);
for my $i (0 .. $n - 1) {
    $dry_sq += ($L[$i] * $L[$i] + $R[$i] * $R[$i]) * 0.5;
    $wet_sq += ($wetL->[$i] ** 2 + $wetR->[$i] ** 2) * 0.5;
}
my $dry_rms = sqrt($dry_sq / $n) || 1e-9;
my $wet_rms = sqrt($wet_sq / $n) || 1e-9;
my $wet_scale = 0.75 * $dry_rms / $wet_rms;

for my $i (0 .. $n - 1) {
    $L[$i] = $L[$i] * 0.88 + $wetL->[$i] * $wet_scale;
    $R[$i] = $R[$i] * 0.88 + $wetR->[$i] * $wet_scale;
}

# Long, slow fade into silence.
my $fade = int(2.0 * $sr);
for my $i (0 .. $fade - 1) {
    my $g = $i / $fade;
    $g = $g * $g * (3 - 2 * $g);
    $L[$n - 1 - $i] *= $g;
    $R[$n - 1 - $i] *= $g;
}

# Normalize gently, leaving headroom.
my $peak = 0.0;
for my $i (0 .. $n - 1) {
    my $al = abs($L[$i]);
    my $ar = abs($R[$i]);
    $peak = $al if $al > $peak;
    $peak = $ar if $ar > $peak;
}
my $norm = $peak > 0 ? 0.62 / $peak : 1.0;

open my $fh, '>:raw', $out or die "cannot write $out: $!\n";
my $data_bytes = $n * 4; # stereo 16-bit
print {$fh} 'RIFF', pack('V', 36 + $data_bytes), 'WAVE',
             'fmt ', pack('VvvVVvv', 16, 1, 2, $sr, $sr * 4, 4, 16),
             'data', pack('V', $data_bytes);
for my $i (0 .. $n - 1) {
    my $sl = int($L[$i] * $norm * 32767 + ($L[$i] >= 0 ? 0.5 : -0.5));
    my $sr_ = int($R[$i] * $norm * 32767 + ($R[$i] >= 0 ? 0.5 : -0.5));
    $sl = 32767 if $sl > 32767;
    $sl = -32768 if $sl < -32768;
    $sr_ = 32767 if $sr_ > 32767;
    $sr_ = -32768 if $sr_ < -32768;
    print {$fh} pack('ss', $sl, $sr_);
}
close $fh;
printf STDERR "wrote %s (%.2fs, peak normalized from %.3f)\n", $out, $dur, $peak;
