import 'package:material_ui/material_ui.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

/// About Us page featuring Master Manikandan's profile, in-app YouTube video,
/// and IITMA tournament training overview.
class AboutUsScreen extends StatefulWidget {
  const AboutUsScreen({super.key});

  @override
  State<AboutUsScreen> createState() => _AboutUsScreenState();
}

class _AboutUsScreenState extends State<AboutUsScreen> {
  static const String _videoId = 'wukbNY7uZS4';
  late final YoutubePlayerController _controller;

  @override
  void initState() {
    super.initState();
    _controller = YoutubePlayerController.fromVideoId(
      videoId: _videoId,
      autoPlay: false,
    );
  }

  @override
  void dispose() {
    _controller.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('About Us — IITMA')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Video Player Card
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: YoutubePlayer(
              controller: _controller,
            ),
          ),
          const SizedBox(height: 16),

          // Instructor Profile Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ClipOval(
                        child: Image.asset(
                          'assets/images/iitma_logo_inside.jpg',
                          width: 48,
                          height: 48,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Master Manikandan',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF0B1F44),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Vanakkam\n\n'
                    'I am myself Manikandan a practitioner and instructor Sithalapakkam branch (Yoga, Karate, and Silambam).\n'
                    'Thank you for choosing our institute for your child\'s success path.\n\n'
                    'From the age of 5 started gaining experience in these three ancient arts from my father the grandmaster of our Institute, I have dedicated my life to mastering the physical, mental, and spiritual disciplines that they encompass.\n\n'
                    'I have been working as a senior editor in Sun TV Network and I awarded with சிலம்பக் கலைச்சுடர் , சிலம்பக் கலை செம்மல் & சகலகலா வேந்தன் award by Mahakavi Bharathiyar\'s great grandson Niranjan Bharathi and we done world record and it has been taken place in divine world records and telecasted in many news channels.\n'
                    'At the age of ten, I participated in a show related to martial arts on Sun TV. It was aired on Sun TV. The name of the show was Jollywood Express.\n\n'
                    'As a Yoga master, I aim to guide students in unlocking their full potential through the practice of Yoga, cultivating flexibility, balance, and inner peace.\n\n'
                    'As a Karate master, I have honed my skills in the art of self-defense, discipline, and focus, drawing from the rich traditions of Okinawa and Japan. I strive to empower students with the confidence, strength, and agility that Karate embodies.\n\n'
                    'As a Silambam Aasan, I have immersed myself in the ancient Tamil art of stick fighting, sword fighting, and unarmed combat. I aim to preserve and promote this precious heritage, sharing its benefits with students seeking physical fitness, and mental clarity.\n\n'
                    'Through my teachings, I seek to harmonize the body, mind, and spirit, guiding students on a transformative journey of self-discovery and empowerment. Let us embark on this journey together, exploring the depths of Yoga, Karate, and Silambam!\n\n'
                    'Thank you',
                    style: TextStyle(height: 1.5, fontSize: 14.5),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Tournaments & Excellence Card
          Card(
            color: const Color(0xFF0B1F44),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Our Institute: Empowering Students to Achieve Excellence',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: const Color(0xFFD4AF37),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'At our institute, we are dedicated to helping our students achieve their goals and reach new heights in various tournaments at the:\n\n'
                    '• State level\n'
                    '• National level\n'
                    '• International level\n'
                    '• Inter School\n\n'
                    'Our experienced team provides guidance, support, and training to ensure our students have the skills and confidence to succeed.\n\n'
                    'Join us and unlock your potential!',
                    style: TextStyle(
                      color: Colors.white,
                      height: 1.5,
                      fontSize: 14.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
