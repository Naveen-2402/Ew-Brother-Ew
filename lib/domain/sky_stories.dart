import 'sky.dart';

/// A short story for [thing]: a [Wanderer], a star's name or a constellation's short name.
/// Empty where there is none.
String storyOf(Object thing) => switch (thing) {
      Wanderer() => _wanderers[thing] ?? '',
      _ => _stars[thing] ??
          _figures[thing] ??
          (_dutch.contains(thing)
              ? 'One of twelve figures from the first Dutch voyages to the south, over 400 years ago.'
              : _tools.contains(thing)
                  ? 'One of 14 figures drawn by a French astronomer around 1750. He filled the southern sky with the tools of his time.'
                  : _gaps.contains(thing)
                      ? 'Drawn in the 1680s by Johannes Hevelius, to fill a gap between the older figures.'
                      : ''),
    };

const _wanderers = {
  Wanderer.moon: 'It always shows us the same face. Twelve people have walked on it, from 1969 to 1972.',
  Wanderer.mercury: 'The smallest planet and the quickest: once around the Sun in 88 days. It never strays far from the Sun, so few people have seen it.',
  Wanderer.venus: 'Thick clouds throw the sunlight back, so it shines brighter than any star. Below them it is hotter than an oven, about 460 °C.',
  Wanderer.mars: 'Rust makes it red. Its biggest volcano is about two and a half times as high as Mount Everest.',
  Wanderer.jupiter: 'More than 1,000 Earths would fit inside. Steady binoculars show up to four of its moons, as Galileo saw them in 1610.',
  Wanderer.saturn: 'Its rings are bits of ice, from dust to the size of a house. A small telescope is enough to see them.',
};

const _belt = "One of the three stars of Orion's belt. Follow their line and you come to Sirius, the brightest star of all.";

const _stars = {
  'Sirius': 'The brightest star of the night, because it is near: its light is less than nine years old. It is also called the Dog Star.',
  'Canopus': 'The second brightest star of the night. Many spacecraft have found their way by it.',
  'Arcturus': "An old orange giant; its light is 37 years old. Follow the curve of the Great Bear's tail and you land on it.",
  'Alpha Centauri': 'Our nearest neighbour after the Sun: its light is a little over four years old. It is really two suns circling each other, with a faint third one.',
  'Vega': 'About 14,000 years ago it was the north star, and in about 12,000 years it will be again. Its light is 25 years old.',
  'Capella': 'It looks like one star but it is four: two yellow giants close together, and two small red ones.',
  'Rigel': 'A blue giant, tens of thousands of times as bright as the Sun. Its light has travelled for more than 800 years.',
  'Procyon': 'Its name means "before the dog": in many places it rises shortly before Sirius, the Dog Star.',
  'Achernar': 'It spins so fast that it is flattened like a pumpkin. Its name means the end of the river.',
  'Betelgeuse': 'So big that it would swallow the Earth if it stood in place of the Sun. One day it will explode, maybe in 100,000 years.',
  'Hadar': 'Together with Alpha Centauri it points the way to the Southern Cross.',
  'Altair': 'It turns once in about nine hours; the Sun takes more than three weeks. Its light is 17 years old.',
  'Acrux': 'The brightest star of the Southern Cross. The long side of the cross points towards the south pole of the sky.',
  'Aldebaran': 'The red eye of the Bull. Its name means the follower, because it follows the Pleiades across the sky.',
  'Spica': 'Two hot blue stars that circle each other every four days. The name means the ear of wheat in the hand of the Maiden.',
  'Antares': 'The red heart of the Scorpion. Its name means rival of Mars, because the two look so alike.',
  'Pollux': 'The brighter one of the Twins. A planet heavier than Jupiter goes around it.',
  'Fomalhaut': 'A lonely bright star in an empty part of the sky. It is young, and a wide ring of dust still goes around it.',
  'Deneb': 'One of the farthest stars that are so easy to see: its light has travelled for well over 1,000 years.',
  'Regulus': 'The heart of the Lion. Its name means little king, and the Moon comes by every month.',
  'Mimosa': 'The second brightest star of the Southern Cross, very hot and blue.',
  'Adhara': 'About 4.7 million years ago this was the brightest star of the night, because it was much nearer then.',
  'Castor': 'It looks like one star, but six stars belong together here.',
  'Gacrux': 'The red top of the Southern Cross, and one of the nearest red giants. Its light is almost 90 years old.',
  'Shaula': 'The sting at the end of the Scorpion.',
  'Bellatrix': 'The shoulder of Orion. Its name means the woman warrior.',
  'Alnitak': _belt,
  'Alnilam': _belt,
  'Mintaka': _belt,
  'Dubhe': 'Follow the line from Merak to Dubhe and go on: you come to the Pole Star.',
  'Merak': 'Follow the line from Merak to Dubhe and go on: you come to the Pole Star.',
  'Polaris': 'The Pole Star stands almost over the north pole, so it stays in place while the whole sky turns. Below it is north.',
  'Alphard': 'Its name means the lonely one. There is no other bright star around it.',
  'Alpheratz': 'A corner of the great square of Pegasus, although it belongs to Andromeda.',
  'Algol': 'The Demon Star. About every three days a darker star passes in front of it, and it fades for some hours.',
  'Denebola': 'Its name means the tail of the Lion.',
  'Mizar': 'Can you see faint Alcor right beside it? People have long used the two to test their eyes.',
  'Alcor': 'The faint one beside Mizar. People have long used the two to test their eyes.',
  'Pleiades': 'The Seven Sisters: young stars that were born together. Most people count six. How many do you see?',
  'Albireo': 'A small telescope splits it into two stars, one golden and one blue.',
  'Thuban': 'This was the north star when the pyramids were built.',
};

const _figures = {
  'And': 'In it lies a faint smudge: the Andromeda galaxy. Its light has travelled for about 2.5 million years.',
  'Aqr': 'Someone pouring water, already drawn in old Babylon. Most of its stars are faint.',
  'Aql': 'The eagle that carried the thunderbolts of Zeus. Its bright star is Altair.',
  'Ara': 'The altar of the gods, far in the south. The Milky Way rises from it like smoke.',
  'Ari': 'Small but famous: about 2,000 years ago the Sun stood here when spring began in the north.',
  'Aur': 'A charioteer with a little goat on the arm. The bright star Capella is the goat.',
  'Boo': 'It looks more like a kite than a herdsman. Orange Arcturus sits at the pointed end.',
  'Cam': 'A giraffe of faint stars, put on the maps about 400 years ago.',
  'Cnc': 'Faint, but in its middle is the Beehive: a swarm of stars, lovely in binoculars.',
  'CVn': 'Two dogs on the leash of the Herdsman, drawn by Johannes Hevelius in the 1680s.',
  'CMa': "The bigger one of Orion's two dogs. It carries Sirius, the brightest star of the night.",
  'CMi': "The smaller one of Orion's two dogs: little more than two stars, one of them bright Procyon.",
  'Cap': 'A goat with the tail of a fish, one of the oldest figures in the sky.',
  'Car': 'Part of the huge ship Argo, which was later split into three. Canopus is its bright star.',
  'Cas': 'The vain queen of the old story. Five stars make a W, or an M when it stands the other way up.',
  'Cen': 'Half man, half horse. Its brightest star, Alpha Centauri, is our nearest neighbour after the Sun.',
  'Cep': "The king beside his queen, Cassiopeia. He looks like a child's drawing of a house.",
  'Cet': 'The sea monster of the old story. Its star Mira grows bright and fades away again every 11 months.',
  'Col': 'The dove that was sent out from the Ark.',
  'Com': 'A queen of Egypt gave her hair for the safe return of her king. The story says it was put in the sky.',
  'CrA': 'A small curve of stars at the feet of the Archer.',
  'CrB': 'A small half circle, one of the few figures that look like their name.',
  'Crv': 'Four stars make a lopsided square. In the old story the crow was sent for water and came back late.',
  'Crt': 'The cup on the back of the Water Snake, beside the Crow.',
  'Cru': 'The smallest constellation of all. It is on the flags of Australia, New Zealand and Brazil.',
  'Cyg': 'A swan flying along the Milky Way. Many people call it the Northern Cross.',
  'Del': 'Small and faint, but it really looks like a leaping dolphin.',
  'Dra': 'A long dragon that winds between the Great Bear and the Little Bear.',
  'Equ': 'Just the head of a little horse, the second smallest constellation.',
  'Eri': "A long river of faint stars. It starts at Orion's foot and ends far in the south, at Achernar.",
  'Gem': 'Two brothers side by side, Castor and Pollux. In December many shooting stars seem to come from here.',
  'Her': 'Four stars make his body. On one side of it lies a ball of some 300,000 stars, a faint smudge in binoculars.',
  'Hya': 'The longest and largest constellation of all. It reaches over more than a quarter of the sky.',
  'Leo': 'It looks its name: a resting lion, with a mane like a question mark turned round. Regulus is its heart.',
  'Lep': 'A hare at the feet of Orion, with his dogs close behind.',
  'Lib': 'Long ago these stars were the claws of the Scorpion. It is the only one of the twelve star signs that is not alive.',
  'Lup': 'A wolf beside the Centaur, far in the south.',
  'Lyr': 'The harp of Orpheus, small but with bright Vega. Vega, Deneb and Altair make a big triangle.',
  'Mon': 'A faint unicorn between the two dogs of Orion, drawn about 400 years ago.',
  'Oph': 'A man holding a snake. The Sun passes here in December, yet it is not one of the twelve star signs.',
  'Ori': 'Find him by the three stars of his belt. Beside it is a hazy spot: a cloud where new stars are being born.',
  'Peg': 'Look for a great square of stars: the body of the winged horse. Only its front half is in the sky.',
  'Per': 'The hero who saved Andromeda. He holds the head of Medusa: the star Algol, which seems to wink.',
  'Psc': 'Two fishes tied together by a long ribbon. The Sun stands here when spring begins in the north.',
  'PsA': 'A fish that drinks what the Water Bearer pours. Its bright mouth is Fomalhaut.',
  'Pup': 'The back of the huge ship Argo, which was later split into three.',
  'Sge': 'Tiny, but it really looks like an arrow. It flies between the Eagle and the Swan.',
  'Sgr': 'Eight of its stars make a teapot. Behind them lies the middle of our galaxy, about 26,000 light years away.',
  'Sco': 'It looks its name: claws, a red heart and a curled sting. It rises when Orion, its old enemy, sets.',
  'Ser': 'A snake in two pieces, held by the Snake Bearer. No other constellation is split like that.',
  'Tau': 'The face is a V of stars with a red eye, Aldebaran. On the shoulder sit the Pleiades.',
  'TrA': 'Three stars close to Alpha Centauri. It is one of twelve figures from the first Dutch voyages to the south.',
  'Tri': 'Small and narrow, and exactly what its name says.',
  'UMa': 'Seven of its stars make the Big Dipper; in India they are the Seven Sages. The two at the end point to the Pole Star.',
  'UMi': 'The tip of its tail is the Pole Star. The whole sky seems to turn around it.',
  'Vel': 'The sails of the old ship Argo. Some of its stars make a false cross, often taken for the Southern Cross.',
  'Vir': 'The second largest constellation. Its one bright star is Spica.',
};

/// Without a story of their own.
const _dutch = {'Aps', 'Cha', 'Dor', 'Gru', 'Hyi', 'Ind', 'Mus', 'Pav', 'Phe', 'Tuc', 'Vol'};
const _tools = {'Ant', 'Cae', 'Cir', 'For', 'Hor', 'Men', 'Mic', 'Nor', 'Oct', 'Pic', 'Pyx', 'Ret', 'Scl', 'Tel'};
const _gaps = {'Lac', 'LMi', 'Lyn', 'Sct', 'Sex', 'Vul'};
