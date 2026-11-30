# Credits

## Third-party assets

Each racer drives a different car. These models are used, with these changes in-game:
- Each model is scaled so its wheelbase matches the car physics.
- The body paint is recoloured per racer.
- The wheels are re-parented so they spin and steer.
- Interior parts are hidden on Low graphics.

The model files in `assets/models/` are unmodified as downloaded.

| Car in game | Model | Author | Licence | Source |
|---|---|---|---|---|
| Golf GTI (player) | "2013 Volkswagen Golf Design Vision GTI" | [Ddiaz Design](https://sketchfab.com/ddiaz-design) | [CC BY-NC-SA 4.0](http://creativecommons.org/licenses/by-nc-sa/4.0/) | https://skfb.ly/pQDEW |
| Focus RS | "2009 Ford Focus RS" | [Ddiaz Design](https://sketchfab.com/ddiaz-design) | [CC BY-NC-SA 4.0](http://creativecommons.org/licenses/by-nc-sa/4.0/) | https://skfb.ly/pDzXT |
| Roadster | "2008 Tesla Roadster" | [the 86 guy](https://sketchfab.com/the_86_guy) | [CC BY 4.0](http://creativecommons.org/licenses/by/4.0/) | https://skfb.ly/oP8Mt |
| M3 E30 | "BMW M3 Coupe (E30) 1986" | [Lexyc16](https://sketchfab.com/Lexyc16) | [CC BY-NC 4.0](http://creativecommons.org/licenses/by-nc/4.0/) | https://skfb.ly/o6OOR |

The M3's tyres and brake discs are merged into one mesh each in the file. In-game they are split into four per-corner meshes, and the model's pre-steered front wheels are straightened.

What these licences mean for Race Air:
- **Attribution (BY, all models):** these credits must stay with the game, in this file and on the main menu.
- **NonCommercial (NC, Golf, Focus and M3):** a build that includes these models must not be sold or used commercially. To sell the game, replace them with assets you have commercial rights to.
- **ShareAlike (SA, Golf and Focus):** if you share an adapted version of these models, you must share it under the same licence.

"Volkswagen", "Golf", "GTI", "Ford", "Focus", "Tesla", "Roadster", "BMW" and "M3" are trademarks of their owners. Race Air is not affiliated with or endorsed by any car manufacturer.

## Title art and logo
`assets/ui/title.png` (the key art on the touch-to-enter screen) was supplied by the project owner for Race Air. `assets/ui/logo.png` is the RACE AIR logo cropped from it. The game shows it on the city's building screens and on the big floating sign.

## Everything else
Code, shaders, track, sky, city, UI, sound effects and music are original to Race Air. The audio is synthesised by `tools/gen_audio.py`.
