<?php

/**
 * @file
 * Captures what the two neo_font build subscribers emit, for parity checking.
 */

use Drupal\neo_build\Event\NeoBuildEvent;
use Drupal\neo_build\Event\NeoBuildInlineEvent;
use Drupal\neo_build\NeoBuildCollection;
use Drupal\neo_build\Scope;

$out = [];

$collection = new NeoBuildCollection(3000, FALSE, '/app', '/app/web', '/app/web/modules/contrib/neo');
$build = \Drupal::service('neo_font.neo_build_event_subscriber');
$build->onBuild(new NeoBuildEvent($collection));
$theme = $collection->getTailwindTheme();
$out['tailwind.fontFamily'] = $theme['fontFamily'] ?? NULL;

foreach ([Scope::Front, Scope::Back] as $scope) {
  $event = new NeoBuildInlineEvent($scope, FALSE);
  $inline = \Drupal::service('neo_font.neo_build_inline_event_subscriber');
  $inline->onInlineBuild($event);
  $out['inline.' . $scope->value . '.data'] = $event->getData();
  $out['inline.' . $scope->value . '.cacheTags'] = $event->getCacheTags();
}

print json_encode($out, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES) . "\n";
