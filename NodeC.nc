/**
 * ANDES Lab - University of California, Merced
 * This class provides the basic functions of a network node.
 *
 * @author UCM ANDES Lab
 * @date   2013/09/03
 *
 */

configuration NodeC {  
}

implementation 
{
   components MainC, Node, ActiveMessageC, CommandHandlerC;
   components NeighborDiscoveryC, FloodingC;
   components DVExchangeC;
   components DistanceVectorC;
   components IPRoutingC;

   Node.Boot -> MainC.Boot;
   Node.AMControl -> ActiveMessageC.SplitControl;
   Node.CommandHandler -> CommandHandlerC.CommandHandler;
   Node.NeighborDiscovery -> NeighborDiscoveryC.NeighborDiscovery;
   Node.Flooding -> FloodingC.Flooding;

   Node.DVExchange -> DVExchangeC.DVExchange;
   DVExchangeC.DV -> DistanceVectorC.DistanceVector;
   DVExchangeC.ND -> NeighborDiscoveryC.NeighborDiscovery;

   Node.IPRouting -> IPRoutingC.IPRouting;
   IPRoutingC.DV -> DistanceVectorC.DistanceVector;
   IPRoutingC.ND -> NeighborDiscoveryC.NeighborDiscovery;
   Node.DV -> DistanceVectorC.DistanceVector;

   components TransportControlP;
   components TransportStreamP;

   #ifdef SOCKET_API_TEST
      components SocketApiTestP;
      components new TimerMilliC() as SocketApiTestTimer;

      SocketApiTestP.Boot -> MainC.Boot;
      SocketApiTestP.Transport -> TransportControlP.Transport;
      SocketApiTestP.TestTimer -> SocketApiTestTimer;
   #endif

   #ifdef EXTRA_CREDIT_CONGESTION
      components CongestionControlP;
      TransportStreamP.CongestionControl -> CongestionControlP.CongestionControl;
   #endif

   components StreamEchoP;
   components new TimerMilliC() as EchoTimer;
   Node.StreamEcho -> StreamEchoP.StreamEcho;
   StreamEchoP.Transport -> TransportControlP.Transport;
   StreamEchoP.EchoTimer -> EchoTimer;

   components TransportTestP;
   components new TimerMilliC() as TransportTestTimer;

   TransportTestP.Transport -> TransportControlP.Transport;
   TransportTestP.TestTimer -> TransportTestTimer;

   components new TimerMilliC() as TransportControlTimer;

   Node.Transport -> TransportControlP.Transport;
   Node.TransportTest -> TransportTestP.TransportTest;

   TransportControlP.TransportStream ->
      TransportStreamP.TransportStream;

   TransportControlP.IPRouting -> IPRoutingC.IPRouting;

   TransportControlP.ControlTimer -> TransportControlTimer;

}
